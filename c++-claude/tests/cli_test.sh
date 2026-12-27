#!/bin/bash
# End-to-end tests of run.sh.
cd "$(dirname "$0")/.." || exit 1
failures=0
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# expect NAME STATUS OUTPUT-REGEX ARGS...
expect() {
    local name=$1 status=$2 pattern=$3 output actual
    shift 3
    output=$(./run.sh "$@" 2>&1)
    actual=$?
    if [[ $actual != "$status" || ! $output =~ $pattern ]]; then
        printf 'failed: %s (status %s)\n%s\n' "$name" "$actual" "$output"
        failures=1
    fi
}

median=$'\n''Median time: [0-9]+\.[0-9][0-9] ms$'

expect "default run"     0 "^wdc(->[a-z]+){48}$median"
expect "other start"     0 "^me(->[a-z]+){48}$median" --start me
expect "region list"     0 "^wdc->(md->va|va->md)$median" --regions wdc,md,va
expect "no route"        0 "^No route exists$median" --regions wdc,ca
expect "unknown start"   1 "^error: " --start zz
expect "start left out"  1 "^error: " --regions md,va
expect "unknown region"  1 "^error: " --regions wdc,zz
expect "empty list"      1 "^error: " --regions ""
expect "missing map"     1 "^error: cannot read" --map "$tmp/none.json"
expect "bad option"      2 "^usage: " --bogus
expect "missing value"   2 "^usage: " --start

# The map is read at run time: a different file gives a different answer.
cat > "$tmp/map.json" <<'JSON'
{"states": {"x": {"name": "X", "borders": ["y"]},
            "y": {"name": "Y", "borders": ["x", "z"]},
            "z": {"name": "Z", "borders": ["y"]}}}
JSON
expect "other map"       0 "^x->y->z$median" --map "$tmp/map.json" --start x

# run.sh must work from any directory.
(cd "$tmp" && "$OLDPWD/run.sh" | head -1 | grep -q '^wdc->') || { echo "failed: other directory"; failures=1; }

[[ $failures == 0 ]] && echo "All command line tests passed"
exit $failures
