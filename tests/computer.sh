#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

keep_awake_requests() {
  case "$(uname -s)" in
    Darwin) pmset -g assertions ;;
    Linux) systemd-inhibit --list --no-pager --no-legend ;;
    *) powercfg //requests ;;
  esac | grep -i "switchblade.theobromine" || true
}
if [ -n "$(keep_awake_requests)" ]; then
  echo "Keep Awake is on, which these tests would mistake for their own. Run: switchblade-theobromine off" >&2
  exit 1
fi

program="$PWD/dist/$(sh ci/asset-name.sh)"
mkdir -p dist
blood build --release -o "$program"
state="$(mktemp -d)"
trap 'rm -rf "$state"' EXIT
export XDG_STATE_HOME="$state"

bash tests/installer.sh "$program"
case "$(uname -s)" in
  Darwin)
    export HOME="$state"
    mkdir -p "$HOME/Library/Application Support"
    bash tests/smoke.sh "$program"
    bash tests/stress.sh "$program" ;;
  Linux)
    dbus-run-session -- bash tests/linux-session.sh "$program" ;;
  *)
    pwsh tests/windows-job.ps1 -Program "$(cygpath -w "$program")"
    pwsh tests/windows-ui.ps1 -Program "$(cygpath -w "$program")" -Picture "$(cygpath -w "$PWD/dist/message.png")"
    bash tests/smoke.sh "$program"
    bash tests/stress.sh "$program" ;;
esac
