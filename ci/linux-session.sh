#!/usr/bin/env bash
# Runs the smoke test on a private session bus. Usage: dbus-run-session -- ci/linux-session.sh PROGRAM
set -euo pipefail
cd "$(dirname "$0")"
echo "-- without a ScreenSaver service, the command must refuse"
if "$1" on 5m; then echo "FAIL: reported success"; exit 1; fi
export SCREENSAVER_LOG="$(mktemp)"
/usr/bin/python3 screensaver.py "$SCREENSAVER_LOG" &
trap 'kill %1' EXIT
timeout 10 sh -c 'until grep -q ready "$0"; do sleep 0.1; done' "$SCREENSAVER_LOG"
./smoke.sh "$1"
