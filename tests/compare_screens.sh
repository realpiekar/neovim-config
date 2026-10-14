#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
BEFORE=$(cd "${1:?usage: compare_screens.sh BEFORE_CONFIG [NAME_PATTERN]}" && pwd)
AFTER=${AFTER:-$root}
OUTPUT=${OUTPUT:-$(mktemp -d)}
export BEFORE AFTER OUTPUT root

run() {
  nvim --clean --headless -c "lua xpcall(dofile, function(problem) io.stderr:write(problem, '\n') vim.cmd('cquit!') end, '$root/tests/screens.lua')"
}
export -f run

names=$(run | grep -E "${2:-.}")
status=0
printf '%s\n' "$names" | xargs -P "${WORKERS:-4}" -I{} bash -c 'SCREEN={} run' || status=1
echo "frames: $OUTPUT"
exit "$status"
