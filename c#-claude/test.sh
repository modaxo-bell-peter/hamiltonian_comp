#!/usr/bin/env bash
# Builds and runs the tests.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
exec dotnet run --project tests/Tests.csproj -c Release
