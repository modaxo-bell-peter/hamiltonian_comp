#!/bin/sh
# Ruby needs no build step. YJIT is enabled when this Ruby supports it.
dir=$(dirname -- "$(readlink -f -- "$0")")
if ruby --yjit -e '' >/dev/null 2>&1; then
    exec ruby --yjit "$dir/main.rb" "$@"
fi
exec ruby "$dir/main.rb" "$@"
