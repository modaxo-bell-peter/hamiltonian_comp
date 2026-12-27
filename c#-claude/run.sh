#!/usr/bin/env bash
# Builds the program and runs it with the given arguments.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1

# Keep standard output for the program; show the build log only if the build fails.
if ! log="$(dotnet build "$here/Tour.csproj" -c Release 2>&1)"; then
    printf '%s\n' "$log" >&2
    exit 1
fi
exec dotnet "$here/bin/Release/net10.0/Tour.dll" "$@"
