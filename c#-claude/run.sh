#!/usr/bin/env bash
# Builds the program, then runs it with the given arguments.
set -euo pipefail
dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DOTNET_NOLOGO=1 DOTNET_CLI_TELEMETRY_OPTOUT=1
if ! log="$(dotnet build "$dir/Tour.csproj" -c Release -v q -o "$dir/bin/run" 2>&1)"; then
    printf '%s\n' "$log" >&2
    exit 1
fi
exec dotnet "$dir/bin/run/tour.dll" "$@"
