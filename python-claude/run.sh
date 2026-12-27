#!/bin/sh
# Python needs no build step.
exec python3 "$(dirname -- "$0")/main.py" "$@"
