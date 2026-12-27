#!/bin/sh
# Build (if needed) and run the route finder, passing all arguments through.
set -e
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cargo build --release --quiet --manifest-path "$dir/Cargo.toml" --target-dir "$dir/target"
exec "$dir/target/release/tour" "$@"
