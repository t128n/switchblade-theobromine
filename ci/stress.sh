#!/usr/bin/env bash
# Sends commands at the moments that are hard to get right. Usage: ci/stress.sh PROGRAM
set -euo pipefail
B="$1"
want() { [[ "$1" == "$2"* ]] || { echo "FAIL: '$1', wanted '$2'"; exit 1; }; }
trap '"$B" off > /dev/null' EXIT

echo "-- many commands at once"
"$B" off > /dev/null
pids=()
for _ in 1 2 3 4 5 6 7 8 9; do "$B" toggle > /dev/null & pids+=($!); done
for pid in "${pids[@]}"; do wait "$pid"; done
want "$("$B" status)" "Keep Awake is on" # an odd number of toggles

echo "-- a command just as the session leaves, 3 seconds after its last message"
for ms in 2900 2940 2960 2980 3000 3020 3040 3060 3100; do
  "$B" off > /dev/null
  sleep "$(printf '%d.%03d' $((ms / 1000)) $((ms % 1000)))"
  want "$("$B" on 5m)" "Keep Awake is on"
done

echo "-- a session that dies"
if command -v taskkill > /dev/null; then taskkill //F //IM "$(basename "$B")" > /dev/null; else pkill -9 -f 'theobromine[^ ]* session'; fi
sleep 0.5
want "$("$B" status)" "Keep Awake is off"
echo "ok: stress"
