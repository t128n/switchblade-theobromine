#!/usr/bin/env bash
# Runs the installer for this system against local files, and checks that it refuses a damaged download.
# Usage: ci/test-installer.sh PROGRAM
set -euo pipefail
asset="$(sh ci/asset-name.sh)"
files="$(mktemp -d)"
cp "$1" "$files/$asset"
(cd "$files" && if command -v sha256sum >/dev/null; then sha256sum "$asset"; else shasum -a 256 "$asset"; fi | sed 's/ \*/  /' > SHA256SUMS)
if [ "${RUNNER_OS:-}" = Windows ]; then
  export THEOBROMINE_BASE_URL="file:///$(cygpath -m "$files")"
  install() { pwsh -NoProfile -Command 'Get-Content -Raw install.ps1 | Invoke-Expression' && powershell -NoProfile -Command 'Get-Content -Raw install.ps1 | Invoke-Expression'; }
  program="$(cygpath -u "$LOCALAPPDATA")/Programs/switchblade-theobromine/switchblade-theobromine.exe"
else
  export HOME="$(mktemp -d)" THEOBROMINE_BASE_URL="file://$files"
  install() { sh < install.sh; }
  program="$HOME/.local/bin/switchblade-theobromine"
fi
install
"$program" status
cmp "$1" "$program"

echo damaged >> "$files/$asset"
if install; then echo "FAIL: installed a damaged download"; exit 1; fi
cmp "$1" "$program"
[ "$(ls -A "$(dirname "$program")")" = "$(basename "$program")" ] || { echo "FAIL: left files behind"; ls -A "$(dirname "$program")"; exit 1; }
echo "ok: installer"
