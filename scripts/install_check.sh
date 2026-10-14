#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
not_checked=2 connection_failed=255
cd "$root"

skip() {
  echo "install check skipped: $*" >&2
  exit "$not_checked"
}

version_of() {
  "$1" --version | sed -nE '1s/^[^0-9]*([0-9]+\.[0-9]+\.[0-9]+).*/v\1/p'
}

pack() {
  git archive --prefix=new/.config/nvim/ "$commit"
  if git rev-parse --verify --quiet "origin/main^{commit}" > /dev/null; then
    git archive --prefix=base/.config/nvim/ origin/main
  fi
  COPYFILE_DISABLE=1 tar --no-xattrs -cf - scripts/install_check tests/helpers.lua
}

stay_connected() {
  while kill -0 "$connection" 2> /dev/null; do
    echo
    sleep 1
  done
}

host=$(git config --get pvim.checkHost) || skip "no server, set it with: git config pvim.checkHost HOST"
commit=$(git rev-parse --verify "${1:-HEAD}^{commit}")
nvim_version=$(version_of nvim)
tree_sitter_version=$(version_of tree-sitter)
fzf_version=$(version_of fzf)
accepts_slower_start=${ACCEPT_SLOWER_START:-no}

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
pack | gzip > "$scratch/payload"
mkfifo "$scratch/input"
echo "install check of $(git log -1 --format='%h %s' "$commit")"
ssh -o BatchMode=yes -o ConnectTimeout=5 -o ServerAliveInterval=5 -o ServerAliveCountMax=3 -- "$host" \
  bash -s -- "$(wc -c < "$scratch/payload")" "$nvim_version" "$tree_sitter_version" "$fzf_version" "$accepts_slower_start" \
  < "$scratch/input" &
connection=$!
exec 3> "$scratch/input"
trap '' PIPE
{ cat scripts/install_check/receive.sh "$scratch/payload" && stay_connected; } 2> /dev/null >&3 || true
status=0
wait "$connection" || status=$?
[ "$status" -ne "$connection_failed" ] || skip "the server cannot be reached"
exit "$status"
