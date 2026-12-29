#!/usr/bin/env bash
# Turns Keep Awake on and off, and asks the operating system, not the helper, whether it worked.
# Usage: ci/smoke.sh PROGRAM
set -euo pipefail
B="$1"

requests() {
  case "$(uname -s)" in
    Darwin) pmset -g assertions | grep "Switchblade Theobromine" || true ;;
    Linux) systemd-inhibit --list --no-pager --no-legend | grep "Switchblade Theobromine" || true
           [ ! -f "${SCREENSAVER_LOG:-/nonexistent}" ] || cat "$SCREENSAVER_LOG" ;;
    *) powercfg //requests | grep -B3 -i "switchblade-theobromine" || true ;;
  esac
}
expect() { # WANT_SYSTEM WANT_SCREEN
  local seen system=no screen=no
  sleep 1
  seen="$(requests)"
  case "$(uname -s)" in
    Darwin) grep -q PreventUserIdleSystemSleep <<<"$seen" && system=yes
            grep -q PreventUserIdleDisplaySleep <<<"$seen" && screen=yes ;;
    Linux) grep -q "sleep" <<<"$seen" && system=yes
           [ "$(grep -E '^(held|released)$' <<<"$seen" | tail -1)" = held ] && screen=yes ;;
    *) seen="$(powercfg //requests | tr -d '\r')"
       awk '/^SYSTEM:/{s=1;next} /^[A-Z]+:/{s=0} s' <<<"$seen" | grep -qi theobromine && system=yes
       awk '/^DISPLAY:/{s=1;next} /^[A-Z]+:/{s=0} s' <<<"$seen" | grep -qi theobromine && screen=yes ;;
  esac
  if [ "$system $screen" != "$1 $2" ]; then
    echo "FAIL: system=$system screen=$screen, wanted system=$1 screen=$2"; echo "$seen"; exit 1
  fi
  echo "  ok: system=$system screen=$screen"
}
run() { echo "\$ $*"; "$B" "$@"; }

run status; expect no no
run on 5m; expect yes yes
run screen rest; expect yes no
run screen on; expect yes yes
run toggle; expect no no
run on 1m; expect yes yes
echo "waiting for the deadline"; sleep 63
run status; expect no no
