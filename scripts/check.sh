#!/usr/bin/env bash
# Everything that has to be clean before a commit: `blood check`, `blood test` and `blood lint`. Tests and lint do not depend on each
# other, so they run at the same time, after a check that both can reuse.
set -uo pipefail
cd "$(dirname "$0")/.."
BLOOD="$(scripts/blood.sh)" || exit 1
export BLOOD_TOOLCHAIN=local
"$BLOOD" check || exit 1
logs="$(mktemp -d)"
trap 'rm -r "$logs"' EXIT
"$BLOOD" test >"$logs/test" 2>&1 & test=$!
"$BLOOD" lint >"$logs/lint" 2>&1 & lint=$!
failed=0
wait "$test" || failed=1
wait "$lint" || failed=1
cat "$logs/test" "$logs/lint"
exit "$failed"
