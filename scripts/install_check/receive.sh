#!/usr/bin/env bash

main() {
  set -euo pipefail
  local payload_bytes=$1 longest_transfer_seconds=60 longest_seconds=300 status=0
  shift
  work=$(mktemp -d /tmp/pvim-check.XXXXXX)
  trap clean_up EXIT
  trap 'exit 1' HUP INT TERM
  timeout "$longest_transfer_seconds" head -c "$payload_bytes" | tar -xzi -C "$work"
  clean_up_after_disconnection "$$" <&0 &> /dev/null &
  { run_checks "$@"; } 2> /dev/null || status=$?
  [ "$status" -ne 124 ] || echo "FAILED: the check took longer than $longest_seconds seconds"
  exit "$status"
}

run_checks() {
  local last_core=$((($(nproc) + 1) / 2 - 1))
  timeout "$longest_seconds" env -i PVIM_CHECK="$work" CACHE="$HOME/.cache/pvim-check" PATH=/usr/local/bin:/usr/bin:/bin \
    nice taskset -c "0-$last_core" bash "$work/scripts/install_check/server.sh" "$@" < /dev/null 2>&1
}

own_processes() {
  grep -lzsxF "PVIM_CHECK=$work" /proc/[0-9]*/environ | cut -d / -f 3
}

stop_own_processes() {
  own_processes | xargs -r kill -KILL 2> /dev/null
  sleep 0.1
}

clean_up() {
  trap '' HUP INT TERM
  set +e
  while [ -n "$(own_processes)" ]; do
    stop_own_processes
  done
  rm -rf "$work"
}

clean_up_after_disconnection() {
  local receiver=$1 longest_silence_seconds=10
  trap - EXIT
  trap '' HUP INT TERM
  set +e
  while kill -0 "$receiver" && read -r -t "$longest_silence_seconds"; do
    :
  done
  kill -TERM "$receiver"
  while kill -0 "$receiver"; do
    stop_own_processes
  done
  clean_up
}

main "$@"
