#!/usr/bin/env bash
# Run one headless Claude Code session in a <language>-claude directory and keep its
# full transcript (including token usage) in results/<dir>.jsonl.
# Usage: tools/run_session.sh go-claude
set -euo pipefail
# Set VERBOSE=1 to watch the session live: VERBOSE=1 tools/run_session.sh ruby-claude
repo=$(cd "$(dirname "$0")/.." && pwd)
dir=${1:?usage: run_session.sh <language>-claude}
cd "$repo/$dir"
eval "$(mise env -s bash)"          # put the mise-managed toolchains on PATH
mkdir -p "$repo/results"
echo "[$(date +%T)] START  $dir"
start=$SECONDS
status=0
claude -p "Read PROBLEM.md in this directory and carry out the task it describes." \
  --output-format stream-json --verbose \
  --permission-mode acceptEdits --allowedTools Bash \
  --add-dir "$repo/problem" \
  2> "$repo/results/$dir.stderr" \
  | { if [ -n "${VERBOSE:-}" ]; then tee "$repo/results/$dir.jsonl" | python3 -I "$repo/tools/watch.py"; else cat > "$repo/results/$dir.jsonl"; fi; } \
  || status=$?
echo "[$(date +%T)] FINISH $dir (exit $status, $((SECONDS - start))s)"
exit $status
