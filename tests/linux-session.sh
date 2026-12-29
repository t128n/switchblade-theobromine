#!/usr/bin/env bash
set -euo pipefail
program="${1:?usage: dbus-run-session -- tests/linux-session.sh PROGRAM}"
cd "$(dirname "$0")"
echo "-- without a ScreenSaver service, the command must refuse"
if "$program" on 5m; then echo "FAIL: reported success"; exit 1; fi
"$program" screen rest && "$program" on 5m
if "$program" screen on; then echo "FAIL: reported success"; exit 1; fi
systemd-inhibit --list --no-pager --no-legend | grep "Switchblade Theobromine" || { echo "FAIL: a refusal ended Keep Awake"; exit 1; }
"$program" screen rest && "$program" off && "$program" screen on
export SCREENSAVER_LOG="$(mktemp)"
/usr/bin/python3 desktop.py "$SCREENSAVER_LOG" &
trap 'kill %1' EXIT
timeout 10 sh -c 'until grep -q ready "$0"; do sleep 0.1; done' "$SCREENSAVER_LOG"
./smoke.sh "$program"
./stress.sh "$program"

echo "-- notifications"
grep "^notification" "$SCREENSAVER_LOG"
for want in "Keep Awake is on | For 5m · screen stays on" "Keep Awake is on | For 5m · screen can rest" \
  "Keep Awake is off | Next time: screen stays on" "Keep Awake is off | The time is up"; do
  grep -qF "notification: $want" "$SCREENSAVER_LOG" || { echo "FAIL: no notification '$want'"; exit 1; }
done
