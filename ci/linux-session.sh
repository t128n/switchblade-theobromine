#!/usr/bin/env bash
# Runs the smoke test on a private session bus. Usage: dbus-run-session -- ci/linux-session.sh PROGRAM
set -euo pipefail
cd "$(dirname "$0")"
echo "-- without a ScreenSaver service, the command must refuse"
if "$1" on 5m; then echo "FAIL: reported success"; exit 1; fi
export SCREENSAVER_LOG="$(mktemp)"
/usr/bin/python3 desktop.py "$SCREENSAVER_LOG" &
trap 'kill %1' EXIT
timeout 10 sh -c 'until grep -q ready "$0"; do sleep 0.1; done' "$SCREENSAVER_LOG"
./smoke.sh "$1"

echo "-- notifications"
grep "^notification" "$SCREENSAVER_LOG"
for want in "Keep Awake is on | For 5m · screen stays on" "Keep Awake is on | For 5m · screen can rest" \
  "Keep Awake is off | Your computer can sleep again" "Keep Awake has ended | The time is up. Your computer can sleep again"; do
  grep -qF "notification: $want" "$SCREENSAVER_LOG" || { echo "FAIL: no notification '$want'"; exit 1; }
done
