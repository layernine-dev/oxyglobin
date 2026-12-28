#!/usr/bin/env bash
# Releases Oxyglobin from this Mac: builds it, lets Apple notarize it, and publishes the disk image, the update for those who
# have it, the plugins of store/ and the Homebrew cask. docs/RELEASING.md has what it needs.
#   scripts/release.sh X.Y.Z NOTES.md
#   DRY_RUN=1   does all but publish, and leaves the files in dist/release
set -euo pipefail
cd "$(dirname "$0")/.."

REPO="layernine-dev/oxyglobin"
TAP="layernine-dev/homebrew-tap"
# Belongs to SPARKLE_PRIVATE_ED_KEY. An app only takes updates signed with that one, so it can never change.
export SPARKLE_PUBLIC_ED_KEY="LZ2F73kioBsXKlaXutGVMJZKdVCRmgeegyKOxLkSmK8="

fail() { echo "error: $*" >&2; exit 1; }
VERSION="${1:-}" NOTES="${2:-}" TAG="v${1:-}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && -s "$NOTES" ]] || fail "usage: scripts/release.sh X.Y.Z NOTES.md"
[[ -f .env.release ]] || fail ".env.release is missing, see docs/RELEASING.md"
# shellcheck disable=SC1091
source .env.release
: "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}" "${ASC_KEY_P8:?}" "${SPARKLE_PRIVATE_ED_KEY:?}"
SIGN_IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ { print $2; exit }')"
[[ -n "$SIGN_IDENTITY" ]] || fail "no Developer ID Application certificate in the keychain"

COMMIT="$(git rev-parse HEAD)"
# Each commit has a higher number than the one before, and Sparkle compares it.
BUILD="$(git rev-list --count HEAD)"
is_tag_free() {
    local found
    found="$(git ls-remote --tags origin "refs/tags/$TAG")" || fail "GitHub did not say whether $TAG is there"
    [[ -z "$found" ]] || fail "the tag $TAG is there already"
}
# What is released is what everyone can see: a commit on main.
if [[ "${DRY_RUN:-}" != 1 ]]; then
    [[ -z "$(git status --porcelain)" ]] || fail "there are changes that are not committed"
    git fetch -q origin main
    [[ "$COMMIT" == "$(git rev-parse origin/main)" ]] || fail "this is not the main branch on GitHub"
    [[ "$(git rev-parse --is-shallow-repository)" == false ]] || fail "this clone has only a part of the history, which the build number counts"
    # GitHub would keep an old tag, and with it another commit than the one that is built here.
    is_tag_free
    before="$(curl -fsSL --retry 3 "https://github.com/$REPO/releases/latest/download/appcast.xml")" || fail "GitHub did not say which version is out"
    before="$(sed -n 's|.*<sparkle:version>\([0-9]*\)</sparkle:version>.*|\1|p' <<<"$before" | sort -n | tail -1)"
    [[ -n "$before" ]] || fail "the published appcast.xml has no version"
    ((BUILD > before)) || fail "build $BUILD is not newer than the one that is out, so no app would update. It needs another commit"
    ! gh release view "$TAG" -R "$REPO" >/dev/null 2>&1 || fail "$TAG is there already"
fi

WORK="$(mktemp -d)"
trap 'rm -r "$WORK"' EXIT
(umask 077 && base64 --decode <<<"$ASC_KEY_P8" >"$WORK/asc.p8")
ASC=(--key "$WORK/asc.p8" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID")
notarize() {
    local result
    result="$(xcrun notarytool submit "$1" "${ASC[@]}" --wait --output-format json)" || true
    if [[ "$(jq -r .status <<<"$result")" != Accepted ]]; then
        echo "$result" >&2
        xcrun notarytool log "$(jq -r .id <<<"$result")" "${ASC[@]}" >&2 || true
        fail "Apple did not notarize $1"
    fi
    echo "Notarized $(basename "$1")"
}

scripts/check.sh
RELEASE=1 APP_VERSION="$VERSION" BUILD_NUMBER="$BUILD" SIGN_IDENTITY="$SIGN_IDENTITY" scripts/build.sh

APP="dist/Oxyglobin.app" OUT="dist/release"
ZIP="$OUT/Oxyglobin-$VERSION.zip" DMG="$OUT/Oxyglobin-$VERSION.dmg"
rm -rf "$OUT"
mkdir -p "$OUT"
# The plugins of store/ are not part of the app, so Apple gets them along with it.
mkdir "$WORK/submit"
ditto "$APP" "$WORK/submit/Oxyglobin.app"
ditto build/store "$WORK/submit/store"
ditto -c -k "$WORK/submit" "$WORK/Oxyglobin.zip"
notarize "$WORK/Oxyglobin.zip"
xcrun stapler staple -q "$APP"
spctl --assess --type exec --verbose=2 "$APP"
ditto -c -k --keepParent "$APP" "$ZIP"

mkdir "$WORK/dmg"
ditto "$APP" "$WORK/dmg/Oxyglobin.app"
ln -s /Applications "$WORK/dmg/Applications"
hdiutil create -quiet -volname Oxyglobin -srcfolder "$WORK/dmg" -format UDZO "$DMG"
codesign --sign "$SIGN_IDENTITY" --timestamp "$DMG"
notarize "$DMG"
xcrun stapler staple -q "$DMG"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"

mkdir "$WORK/feed"
cp "$ZIP" "$WORK/feed/"
cp "$NOTES" "$WORK/feed/Oxyglobin-$VERSION.md"
printf '%s' "$SPARKLE_PRIVATE_ED_KEY" | "$(mise where github:sparkle-project/Sparkle)/bin/generate_appcast" --ed-key-file - \
    --embed-release-notes --download-url-prefix "https://github.com/$REPO/releases/download/$TAG/" \
    --link "https://github.com/$REPO" -o "$OUT/appcast.xml" "$WORK/feed"
grep -q 'sparkle:edSignature' "$OUT/appcast.xml" || fail "the update is not signed: the two Sparkle keys do not belong together"
cp dist/store/*.zip "$OUT/"

cat >"$OUT/oxyglobin.rb" <<CASK
cask "oxyglobin" do
  version "$VERSION"
  sha256 "$(shasum -a 256 "$DMG" | cut -d' ' -f1)"

  url "https://github.com/$REPO/releases/download/v#{version}/Oxyglobin-#{version}.dmg"
  name "Oxyglobin"
  desc "Launcher, paste history and text expander"
  homepage "https://github.com/$REPO"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :sequoia

  app "Oxyglobin.app"

  uninstall quit: "dev.layernine.oxyglobin"

  zap trash: [
    "~/Library/Application Support/Oxyglobin",
    "~/Library/Caches/Oxyglobin",
    "~/Library/Preferences/dev.layernine.oxyglobin.plist",
  ]
end
CASK

if [[ "${DRY_RUN:-}" == 1 ]]; then echo "Not published. The files are in $OUT"; exit; fi

[[ "$(git rev-parse HEAD)" == "$COMMIT" && -z "$(git status --porcelain)" ]] || fail "the source changed during the build"
is_tag_free
# As a draft first, so nobody sees a release that has only some of its files.
gh release create "$TAG" -R "$REPO" --draft --title "Oxyglobin $VERSION" --notes-file "$NOTES" --target "$COMMIT" \
    "$DMG" "$ZIP" "$OUT/appcast.xml" "$OUT"/plugin-*.zip
gh release edit "$TAG" -R "$REPO" --draft=false --latest

CASK="repos/$TAP/contents/Casks/oxyglobin.rb"
sha="$(gh api "$CASK" --jq .sha 2>/dev/null)" || sha=""
gh api -X PUT "$CASK" -f message="Update Oxyglobin to $VERSION" -f content="$(base64 -i "$OUT/oxyglobin.rb")" \
    ${sha:+-f sha="$sha"} --silent
echo "Published https://github.com/$REPO/releases/tag/$TAG"
