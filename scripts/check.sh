#!/usr/bin/env bash
# Everything that has to be clean before a commit: `blood check`, `blood test` and `blood lint`. Tests and lint do not depend on each
# other, so they run at the same time, after a check that both can reuse. Works on Linux too, without the tests that need macOS.
set -uo pipefail
cd "$(dirname "$0")/.."
BLOOD="$(scripts/blood.sh)" || exit 1
export BLOOD_TOOLCHAIN=local
# The packages of this very version of Blood. Not in the repository, because nothing pins it.
"$BLOOD" pkg lock || exit 1
"$BLOOD" check || exit 1
logs="$(mktemp -d)"
trap 'rm -r "$logs"' EXIT
only=()
[[ "$(uname)" == Darwin ]] || only=(--skip-tag mac)
"$BLOOD" test ${only[@]+"${only[@]}"} >"$logs/test" 2>&1 & test=$!
"$BLOOD" lint >"$logs/lint" 2>&1 & lint=$!
failed=0
wait "$test" || failed=1
wait "$lint" || failed=1
cat "$logs/test" "$logs/lint"
if [[ "$(uname)" == Darwin ]]; then
    xcrun swiftc -j 2 -parse-as-library kit/WindowLayout{,Tests}.swift -o "$logs/layout" && "$logs/layout" || failed=1
    xcrun swiftc -j 2 -parse-as-library kit/PagePicture{,Tests}.swift -o "$logs/picture" && "$logs/picture" || failed=1
    xcrun swiftc -j 2 -parse-as-library kit/MarkdownPage{,Tests}.swift -o "$logs/markdown" && "$logs/markdown" || failed=1
fi
exit "$failed"
