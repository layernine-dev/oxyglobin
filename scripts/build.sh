#!/usr/bin/env bash
# Builds "dist/Oxyglobin Dev.app": the core, and each folder in plugins/ as a library. A plugin folder can also have `files/`,
# and `helper/build.sh`, which builds programs of its own. The app does the same with the plugins of the user, so nothing
# here may be only for ours. Those in store/ are built the same way, but go to dist/store as downloads. The app only has
# the list of them.
# For macOS, "Oxyglobin Dev" is an app of its own. So it asks for its own permissions, once, and keeps them from one build to
# the next, and the installed Oxyglobin keeps its own. That takes a certificate: ad-hoc signed, each build is a new app.
# Needs an Apple silicon Mac, the Xcode command line tools, and mise, which gets Sparkle. `blood.sh` gets the latest Blood.
#   RELEASE=1              builds dist/Oxyglobin.app, the app that people install, as scripts/release.sh does
#   APP_VERSION            default: the one in packaging/Info.plist
#   BUILD_NUMBER           has to go up with each release, default 1
#   SIGN_IDENTITY          default: the Apple Development certificate, or ad-hoc if there is none
#   STORE_URL              where the app gets the plugins of store/, default: the release of this version, or dist/store
#   SPARKLE_PUBLIC_ED_KEY  turns updates on. Without it, the app does not look for new versions
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "${RELEASE:-}" == 1 ]]; then
    NAME="Oxyglobin" ID="dev.layernine.oxyglobin" EXECUTABLE="Oxyglobin" SCHEME="oxyglobin"
else
    NAME="Oxyglobin Dev" ID="dev.layernine.oxyglobin.dev" EXECUTABLE="OxyglobinDev" SCHEME="oxyglobin-dev" # Links go to one app only.
fi
APP="dist/$NAME.app"
RESOURCES="$APP/Contents/Resources"
FEED="https://github.com/layernine-dev/oxyglobin/releases/latest/download/appcast.xml"
export MACOSX_DEPLOYMENT_TARGET=15.0

mise install
BLOOD="$(scripts/blood.sh)"
export BLOOD_TOOLCHAIN=local
"$BLOOD" pkg lock # The packages of this very version of Blood.
SPARKLE_DIR="$(mise where github:sparkle-project/Sparkle)"

if [[ -z "${SIGN_IDENTITY:-}" ]]; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning | awk '/Apple Development/ { print $2; exit }')"
    SIGN_IDENTITY="${SIGN_IDENTITY:--}"
fi
# Apple only notarizes a hardened runtime, a Developer ID and a timestamp.
SIGN=(codesign --force --options runtime --sign "$SIGN_IDENTITY")
if [[ "$SIGN_IDENTITY" == "Developer ID"* ]]; then SIGN+=(--timestamp); else SIGN+=(--timestamp=none); fi
is_program() { [[ -f "$1" && "$(file -b "$1")" == Mach-O* ]]; }

mkdir -p build/plugins
# Two at a time, because the compiler takes a lot of memory. xargs fails if one of them does.
build_one() {
    if [[ "$1" == app ]]; then "$BLOOD" build oxyglobin.main -o build/Oxyglobin
    else "$BLOOD" build "${1%/}" --emit cdylib -o "build/plugins/$(basename "$1").dylib"; fi
}
export BLOOD
export -f build_one
printf '%s\0' app plugins/*/ store/*/ | xargs -0 -n 1 -P 2 bash -c 'build_one "$1"' build

# What each brings along, gathered as `app/builder.blood` does it.
for folder in plugins/*/ store/*/; do
    name="$(basename "$folder")"
    made="$PWD/build/files/$name"
    rm -rf "$made"
    mkdir -p "$made"
    [[ ! -d "$folder/files" ]] || cp -R "$folder/files/" "$made/"
    if [[ -f "$folder/helper/build.sh" ]]; then
        mkdir -p "build/work/$name"
        /bin/bash "$folder/helper/build.sh" "$made" "$PWD/build/work/$name"
    fi
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Frameworks" "$APP/Contents/Helpers" \
    "$RESOURCES/plugins" "$RESOURCES/files" "$RESOURCES/kit" "$RESOURCES/agents" "$RESOURCES/licenses"
cp build/Oxyglobin "$APP/Contents/MacOS/$EXECUTABLE"
PLIST="$APP/Contents/Info.plist"
cp packaging/Info.plist "$PLIST"
plutil -replace CFBundleIdentifier -string "$ID" "$PLIST"
plutil -replace CFBundleName -string "$NAME" "$PLIST"
plutil -replace CFBundleExecutable -string "$EXECUTABLE" "$PLIST"
plutil -replace CFBundleURLTypes.0.CFBundleURLName -string "$ID" "$PLIST"
plutil -replace CFBundleURLTypes.0.CFBundleURLSchemes -json "[\"$SCHEME\"]" "$PLIST" # All of them: with an index, it would add one.
[[ -z "${APP_VERSION:-}" ]] || plutil -replace CFBundleShortVersionString -string "$APP_VERSION" "$PLIST"
plutil -replace CFBundleVersion -string "${BUILD_NUMBER:-1}" "$PLIST"
if [[ -n "${SPARKLE_PUBLIC_ED_KEY:-}" ]]; then
    plutil -insert SUFeedURL -string "$FEED" "$PLIST"
    plutil -insert SUPublicEDKey -string "$SPARKLE_PUBLIC_ED_KEY" "$PLIST"
    plutil -insert SUEnableAutomaticChecks -bool true "$PLIST"
fi
# Without what only Intel Macs and compilers need.
ditto --arch arm64 "$SPARKLE_DIR/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
for part in Headers PrivateHeaders Modules; do
    rm -r "$APP/Contents/Frameworks/Sparkle.framework/"{"$part","Versions/B/$part"}
done
# Compiled from packaging/AppIcon.icon, which takes the full Xcode. After changing it, run:
#   xcrun actool packaging/AppIcon.icon --compile packaging --app-icon AppIcon --platform macosx \
#     --minimum-deployment-target 15.0 --output-partial-info-plist /dev/null
cp packaging/AppIcon.icns packaging/Assets.car "$RESOURCES/"
for folder in plugins/*/; do cp "build/plugins/$(basename "$folder").dylib" "$RESOURCES/plugins/"; done
# Apple wants programs in Helpers, so each leaves a link in its plugin's folder.
for folder in plugins/*/; do
    name="$(basename "$folder")"
    ditto "build/files/$name" "$RESOURCES/files/$name"
    for file in "$RESOURCES/files/$name"/*; do
        if is_program "$file"; then
            program="$name-$(basename "$file")"
            mv "$file" "$APP/Contents/Helpers/$program"
            ln -s "../../../Helpers/$program" "$file"
        elif [[ "$file" == *.license ]]; then
            mv "$file" "$RESOURCES/licenses/$(basename "$file" .license).txt"
        fi
    done
done
# The downloads. The app only installs one that has the hash in its list, and only loads it while each of its files has the hash
# that is there too. The list is covered by the signature of the app.
STORE="$PWD/dist/store"
if [[ -z "${STORE_URL:-}" ]]; then
    STORE_URL="$STORE"
    [[ "${RELEASE:-}" != 1 ]] ||
        STORE_URL="https://github.com/layernine-dev/oxyglobin/releases/download/v$(plutil -extract CFBundleShortVersionString raw "$PLIST")"
fi
rm -rf "$STORE" build/store
mkdir -p "$STORE"
for folder in store/*/; do
    name="$(basename "$folder")"
    made="build/store/$name"
    mkdir -p "$made"
    cp "build/plugins/$name.dylib" "$made/plugin.dylib"
    ditto "build/files/$name" "$made/files"
    for file in "$made/files"/*; do
        ! is_program "$file" || "${SIGN[@]}" "$file"
    done
    "${SIGN[@]}" "$made/plugin.dylib"
    [[ -z "$(find "$made" -type l)" ]] || { echo "$name has a link in it, which the app does not load" >&2; exit 1; }
    contents="$(cd "$made" && find . -type f ! -name .DS_Store | sort | while IFS= read -r file; do
        jq -n --arg path "${file#./}" --arg sha256 "$(shasum -a 256 <"$file" | cut -d' ' -f1)" '{path: $path, sha256: $sha256}'
    done | jq -s .)"
    zip="$STORE/plugin-$name.zip"
    ditto -c -k --norsrc "$made" "$zip"
    jq --arg name "$name" --arg url "$STORE_URL/plugin-$name.zip" --arg sha256 "$(shasum -a 256 "$zip" | cut -d' ' -f1)" \
        --argjson bytes "$(stat -f %z "$zip")" --argjson contents "$contents" \
        '{name: $name} + . + {url: $url, sha256: $sha256, bytes: $bytes, contents: $contents}' "${folder}store.json"
done | jq -s . >"$RESOURCES/store.json"
for file in kit/*.blood; do [[ "$file" == *_tests.blood ]] || cp "$file" "$RESOURCES/kit/"; done
cp kit/WindowLayout.swift kit/PagePicture.swift kit/MarkdownPage.swift "$RESOURCES/kit/"
# For AI agents: our skill, with the source of every plugin here to learn from, and the skill that
# comes with this version of Blood.
SKILLS="$RESOURCES/agents/skills"
cp -R agents/ "$RESOURCES/agents/"
mkdir -p "$SKILLS/oxyglobin-plugin/examples"
for file in plugins/*/*.blood store/*/*.blood examples/*/*.blood; do
    [[ "$file" == */package.blood ]] || cp "$file" "$SKILLS/oxyglobin-plugin/examples/"
done
for folder in plugins/*/helper store/*/helper examples/*/helper; do
    [[ ! -d "$folder" ]] || cp -R "$folder" "$SKILLS/oxyglobin-plugin/examples/$(basename "$(dirname "$folder")")-helper"
done
BLOOD_HOME="$(dirname "$(readlink -f "$BLOOD")")"
[[ -f "$BLOOD_HOME/share/skill/SKILL.md" ]] || BLOOD_HOME="$(dirname "$BLOOD_HOME")"
[[ -f "$BLOOD_HOME/share/skill/SKILL.md" ]] || BLOOD_HOME="$HOME/.blood/default"
cp -R "$BLOOD_HOME/share/skill" "$SKILLS/blood"
rm "$SKILLS/blood/"*.sig # 2 MB of signatures, which `blood map --sig` shows too.
cp "$BLOOD_HOME/LICENSE" "$SKILLS/blood/"
cp LICENSE "$RESOURCES/licenses/Oxyglobin.txt"
cp licenses/* "$RESOURCES/licenses/"
cp "$SPARKLE_DIR/LICENSE" "$RESOURCES/licenses/Sparkle.txt"

# From the inside out.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
"${SIGN[@]}" "$SPARKLE/Versions/B/XPCServices/Installer.xpc"
"${SIGN[@]}" --preserve-metadata=entitlements "$SPARKLE/Versions/B/XPCServices/Downloader.xpc"
"${SIGN[@]}" "$SPARKLE/Versions/B/Autoupdate" "$SPARKLE/Versions/B/Updater.app"
"${SIGN[@]}" "$SPARKLE"
"${SIGN[@]}" "$RESOURCES"/plugins/*.dylib
for file in "$APP"/Contents/Helpers/*; do
    ! is_program "$file" || "${SIGN[@]}" "$file"
done
"${SIGN[@]}" --entitlements packaging/entitlements.plist "$APP"
codesign --verify --deep --strict "$APP"
# The app must not say that it runs on a macOS for which the compiler did not make it.
for file in "$APP/Contents/MacOS/$EXECUTABLE" "$RESOURCES"/plugins/*.dylib; do
    needs="$(otool -l "$file" | awk '$1 == "minos" { print $2; exit }')"
    [[ "$(printf '%s\n' "$needs" "$MACOSX_DEPLOYMENT_TARGET" | sort -V | tail -1)" == "$MACOSX_DEPLOYMENT_TARGET" ]] ||
        { echo "$file needs macOS $needs" >&2; exit 1; }
done
echo "Built $APP"
