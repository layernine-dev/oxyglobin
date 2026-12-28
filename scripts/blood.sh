#!/usr/bin/env bash
# Prints the path of the latest release of Blood, after installing it into ~/.blood if it is not there. Nothing here is pinned
# to a version: Blood moves fast, and falling behind makes the next step harder.
#   BLOOD=/path/to/blood   uses that one and looks for nothing
set -euo pipefail
if [[ -n "${BLOOD:-}" ]]; then echo "$BLOOD"; exit; fi
export BLOOD_TOOLCHAIN=local
blood="$HOME/.blood/bin/blood"
# The page of the latest release redirects to its tag, and unlike the API it has no limit for each address.
latest="$(curl -fsS --max-time 20 -o /dev/null -w '%{redirect_url}' https://github.com/anomalyco/blood/releases/latest || true)"
latest="${latest##*/v}"
if [[ -z "$latest" ]]; then
    [[ -x "$blood" ]] || { echo "Blood is not installed, and GitHub does not answer" >&2; exit 1; }
    echo "warning: could not ask for the latest Blood, using the installed one" >&2
elif [[ ! -x "$blood" || "$("$blood" --version | cut -d' ' -f2)" != "$latest" ]]; then
    script="$(mktemp)"
    trap 'rm "$script"' EXIT
    curl -fsSL --retry 3 --max-time 90 -o "$script" "https://raw.githubusercontent.com/anomalyco/blood/v$latest/tools/install/install.sh"
    (cd "$HOME" && sh "$script" --repo anomalyco/blood --root "$HOME/.blood" --version "$latest") >&2
fi
"$blood" --version >&2
echo "$blood"
