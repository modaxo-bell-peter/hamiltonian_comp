#!/bin/sh
# Ruby needs no build step.
exec ruby "$(dirname -- "$0")/main.rb" "$@"
