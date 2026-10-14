#!/usr/bin/env bash
set -euo pipefail

nvim_version=$1 tree_sitter_version=$2 fzf_version=$3 accepts_slower_start=$4
work=$PVIM_CHECK
check=$work/scripts/install_check
logs=$work/logs
sample=$work/sample
config=.config/nvim

mkdir -p "$logs" "$work/bin" "$work/tmp" "$work/errors"
ln -s "$check/tree_sitter.sh" "$work/bin/tree-sitter"
export LANG=C.UTF-8 TERM=xterm-256color COLORTERM=truecolor SHELL=/bin/sh TMPDIR=$work/tmp
export TREE_SITTER=$CACHE/tree-sitter-$tree_sitter_version/tree-sitter
export PATH=$work/bin:$CACHE/nvim-$nvim_version/bin:$CACHE/fzf-$fzf_version:$PATH

step() {
  local name=$1 began=$SECONDS
  shift
  if "$@" &> "$logs/$name"; then
    echo "passed: $name, $((SECONDS - began)) s"
  else
    echo "FAILED: $name"
    sed 's/.*\r//; s/\x1b\[[0-9;]*m//g' "$logs/$name" | tail -n 25
    return 1
  fi
}

install() (
  export HOME=$work/$1 LOCK_FILE=$work/$1/lock.json ERRORS_FILE=$work/errors/$1
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=advice.detachedHead GIT_CONFIG_VALUE_0=false
  cp "$HOME/$config/lazy-lock.json" "$LOCK_FILE"
  nvim --headless --cmd "luafile $check/messages.lua" "${@:2}" -c "luafile $check/install.lua" -c "cquit!"
)

install_base() {
  if cmp -s "$work/new/$config/lazy-lock.json" "$work/base/$config/lazy-lock.json"; then
    install base
  else
    install base -c "Lazy! restore"
  fi
}

run_tests() {
  cd "$work/new/$config" && HOME=$work/new nvim --clean --headless -l tests/run.lua 2>&1 | sed '/^stack traceback/,/^$/d'
}

open_everything() {
  HOME=$work/new timeout 60 nvim --clean --headless -l "$check/features.lua" "$sample" "$work/errors"
}

compare_start() {
  HOME=$work/new nvim --clean --headless -l "$check/startup.lua" "$sample" "$work/new" "$work/base" "$accepts_slower_start"
}

step tools bash "$check/tools.sh" "$nvim_version" "$tree_sitter_version" "$fzf_version"
step installation install new
step tests run_tests &
tests=$!
failed=0
if [ -d "$work/base" ]; then
  mkdir "$work/base/.local"
  cp -a "$work/new/.local/share" "$work/base/.local/"
  install_base &> "$logs/base" &
  base=$!
fi
step "files and windows" open_everything || failed=1
wait "$tests" || failed=1
[ "$failed" -eq 0 ] || exit 1
if [ -z "${base:-}" ]; then
  echo "not compared: start time, there is no origin/main"
elif ! wait "$base"; then
  echo "not compared: start time, origin/main does not install"
  tail -n 5 "$logs/base"
else
  compare_start
fi
