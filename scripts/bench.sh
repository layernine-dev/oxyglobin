#!/usr/bin/env bash
# Measures how fast and how large Oxyglobin is, and fails if a number is over its limit in scripts/bench.json.
#   scripts/bench.sh                 what a key costs, the clipboard history, and the size of the programs. Opens no app
#   scripts/bench.sh --running PID   a running Oxyglobin that is left alone for a minute: memory, processor and the size of the app. Opens its
#                                    panel a few times before that, because what was never used takes half of the memory
#   ... --update                     makes the new numbers the baseline. Refuses if a limit would go up by that
#   ... --update --raise             also then. Only if the user has decided that the feature is worth it
# Times only count on the kind of Mac that the baseline is from. On others they are shown, and only sizes can fail.
# `app/bench.blood` measures, in a sandbox: it cannot read the apps and settings of the user, or write outside of its own folder.
set -euo pipefail
cd "$(dirname "$0")/.."
BASELINE="$PWD/scripts/bench.json"

pid="" update=0 raise=0
while (($#)); do
    case "$1" in
        --running) pid="${2:?needs the number of a process}"; shift ;;
        --update) update=1 ;;
        --raise) raise=1 ;;
        *) sed -n '2,10s/^# \{0,1\}//p' "$0"; exit 2 ;;
    esac
    shift
done
work="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -r "$work"' EXIT

# Each of these writes lines with a name and a number.
running() {
    local program from to
    program="$(ps -p "$pid" -o comm=)" || { echo "There is no process $pid" >&2; return 1; }
    # The same each time, so that it does not matter what was done before. The panel closes when another app comes to the front.
    local scheme=oxyglobin link
    [[ "$program" != *Dev ]] || scheme=oxyglobin-dev
    for link in open "search?q=a" list/clipboard "search?q=cb%20e" "search?q=12*7" open; do open "$scheme://$link"; sleep 1; done
    open -a Finder
    sleep 10
    spent() { ps -p "$pid" -o time= | awk -F: '{ all = 0; for (i = 1; i <= NF; i++) all = all * 60 + $i; print all }'; }
    from="$(spent)"
    sleep 60
    to="$(spent)"
    awk -v from="$from" -v to="$to" 'BEGIN { printf "idle_cpu %d\n", (to - from) / 60 * 100000 + 0.5 }'
    footprint -p "$pid" -f bytes | awk '/Footprint:/ { for (i = 1; i < NF; i++) if ($i == "Footprint:") print "idle_memory", $(i + 1) }'
    du -sk "${program%/Contents/MacOS/*}" | awk '{ print "app_size", $1 * 1024 }'
}
sizes() {
    echo "core_size $(stat -f %z build/Oxyglobin)"
    # Not those of store/, which are not in the app.
    for folder in plugins/*/; do stat -f %z "build/plugins/$(basename "$folder").dylib"; done | awk '{ all += $1 } END { print "plugins_size", all }'
}
SANDBOX='(version 1) (allow default) (deny network*)
(deny file-write*) (allow file-write* (subpath (param "HOME")) (literal "/dev/null"))
(deny file-read* (subpath "/Applications") (subpath "/System/Applications")
    (subpath (string-append (param "REAL_HOME") "/.config")) (subpath (string-append (param "REAL_HOME") "/Library")))'
times() {
    local i
    for i in 1 2 3 4 5; do
        mkdir "$work/home"
        HOME="$work/home" sandbox-exec -D HOME="$work/home" -D REAL_HOME="$HOME" -p "$SANDBOX" build/bench "$PWD/build/plugins"
        rm -r "$work/home"
    done
}

# The median for each name, or less if it was less before.
settle() {
    jq -Rn --slurpfile before "$work/found" '[inputs | split(" ") | {name: .[0], value: (.[1] | tonumber)}] | group_by(.name)
        | map({key: .[0].name, value: (map(.value) | sort | .[length / 2 | floor])}) | from_entries
        | with_entries(.value = ([.value, ($before[0][.key] // .value)] | min))' "$work/lines" >"$work/new"
    mv "$work/new" "$work/found"
}
# The names that are over their limit.
broken() {
    jq -r --slurpfile base "$BASELINE" --argjson same "$same" 'to_entries[] | . as $n | $base[0].numbers[.key] // empty
        | select(($same or ($n.key | endswith("_size"))) and $n.value > .limit) | $n.key' "$work/found"
}

[[ -f "$BASELINE" ]] || echo '{"mac": "", "numbers": {}}' >"$BASELINE"
mac="$(sysctl -n hw.model), $(sysctl -n machdep.cpu.brand_string)"
same=false
[[ "$mac" != "$(jq -r .mac "$BASELINE")" ]] || same=true
echo '{}' >"$work/found"

if [[ -n "$pid" ]]; then
    running >"$work/lines"
    settle
else
    BLOOD="$(scripts/blood.sh)"
    export BLOOD_TOOLCHAIN=local MACOSX_DEPLOYMENT_TARGET=26.0 # As in build.sh.
    "$BLOOD" pkg lock >&2
    mkdir -p build/plugins
    "$BLOOD" build oxyglobin.main -o build/Oxyglobin >&2
    "$BLOOD" build oxyglobin.bench -o build/bench >&2
    for folder in plugins/*/; do "$BLOOD" build "${folder%/}" --emit cdylib -o "build/plugins/$(basename "$folder").dylib" >&2; done
    # Something else that runs can make it slow for a while. What is slow three times is slow.
    for _ in 1 2 3; do
        { sizes; times; } >"$work/lines"
        settle
        [[ -n "$(broken)" ]] || break
    done
fi

jq -r --slurpfile base "$BASELINE" --argjson same "$same" '
    def show($name): if . == null then "-" elif ($name | endswith("_cpu")) then "\(. / 1000) %"
        elif ($name | test("_size|_memory")) then "\(. / 10000 | round / 100) MB" else "\(. / 10 | round / 100) µs" end;
    ["what", "now", "baseline", "limit", ""], (to_entries[] | . as $n | $base[0].numbers[.key] as $b
        | [.key, (.value | show($n.key)), ($b.value | show($n.key)), ($b.limit | show($n.key)),
            (if $b == null then "new" elif ($same or ($n.key | endswith("_size")) | not) then "another Mac"
             elif .value > $b.limit then "OVER THE LIMIT" else "ok" end)]) | @tsv' "$work/found" | column -t -s "$(printf '\t')"

over="$(broken)"
if ((update)); then
    # A limit leaves room for noise: a tenth for sizes, a quarter for times and memory, and as much again for the
    # processor at rest, which depends on what else happens on the Mac.
    jq --slurpfile base "$BASELINE" --arg mac "$mac" --argjson same "$same" '{mac: $mac, numbers: ((if $same then $base[0].numbers else {} end)
        + with_entries(.key as $key | .value |= {value: ., limit: (. * (if $key | endswith("_size") then 1.1 elif $key | endswith("_cpu") then 2 else 1.25 end) | ceil)}))}' \
        "$work/found" >"$work/baseline"
    higher="$(jq -r --slurpfile base "$BASELINE" '.numbers | to_entries[] | select(.value.limit > ($base[0].numbers[.key].limit // .value.limit)) | .key' "$work/baseline")"
    if [[ -n "$higher" ]] && ! ((raise)); then
        echo "Not updated, because these limits would go up:" $higher >&2
        exit 1
    fi
    cat "$work/baseline" >"$BASELINE"
    echo "Updated ${BASELINE#"$PWD/"}"
elif [[ -n "$over" ]]; then
    echo "Over the limit:" $over >&2
    exit 1
fi
