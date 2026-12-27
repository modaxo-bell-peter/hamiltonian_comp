#!/bin/sh
# End-to-end tests of run.sh.
cd "$(dirname "$0")/.." || exit 1
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
failures=0
fail() { echo "FAIL: $1"; failures=$((failures + 1)); }

# Is the first line of $1 a valid route over $2 regions starting at $3?
# Borders are re-read from states.json here, independently of the C++ loader.
valid() {
    awk -v want="$2" -v start="$3" '
        FNR == NR {
            if ($0 ~ /"borders"/) inside = 1
            else if (inside && $0 ~ /]/) inside = 0
            else if (inside) { gsub(/[ ",]/, ""); edge[code, $0] = 1 }
            else if ($0 ~ /^    "[a-z]+": *\{/) { split($0, q, "\""); code = q[2] }
            next
        }
        FNR == 1 {
            n = split($0, r, "->")
            if (n != want || r[1] != start) bad = 1
            for (i = 1; i <= n; i++) if (seen[r[i]]++) bad = 1
            for (i = 2; i <= n; i++) if (!((r[i-1], r[i]) in edge)) bad = 1
        }
        END { exit bad || !n }
    ' states.json "$1"
}
timed() { tail -n 1 "$1" | grep -Eq '^Median time: [0-9]+\.[0-9]{2} ms$'; }

for threads in "" "--threads 1" "--threads 8"; do
    # shellcheck disable=SC2086
    ./run.sh $threads >"$tmp/out" || fail "run $threads"
    valid "$tmp/out" 49 wdc || fail "route $threads"
    timed "$tmp/out" || fail "timing line $threads"
    [ "$(wc -l <"$tmp/out")" -eq 2 ] || fail "line count $threads"
done

./run.sh --start me >"$tmp/out" && valid "$tmp/out" 49 me || fail "other start"
./run.sh --start va --regions va,md,wdc >"$tmp/out" && valid "$tmp/out" 3 va || fail "other regions"
./run.sh --start nh >"$tmp/out" || fail "no-route exit status"
[ "$(head -n 1 "$tmp/out")" = "No route exists" ] || fail "no-route message"
timed "$tmp/out" || fail "no-route timing line"

# run.sh must work from elsewhere, and accept another data file.
(cd "$tmp" && "$OLDPWD/run.sh" >out) && valid "$tmp/out" 49 wdc || fail "other directory"
echo '{"states":{"x":{"name":"X","borders":["y"]},"y":{"name":"Y","borders":["x"]}}}' >"$tmp/two.json"
[ "$(./run.sh --data "$tmp/two.json" --start y | head -n 1)" = "y->x" ] || fail "other data file"

for bad in "--threads 0" "--threads x" "--threads 2x" "--threads" "--start zz" \
           "--regions md,va" "--regions wdc,zz" "--data $tmp/none" "--bogus 1"; do
    # shellcheck disable=SC2086
    ./run.sh $bad >"$tmp/out" 2>"$tmp/err"
    [ $? -eq 2 ] && [ -s "$tmp/err" ] && [ ! -s "$tmp/out" ] || fail "should reject: $bad"
done

[ "$failures" -eq 0 ] && echo "All command-line tests passed"
[ "$failures" -eq 0 ]
