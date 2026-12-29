#!/usr/bin/env bash
set -euo pipefail
program_under_test="${1:?usage: tests/installer.sh PROGRAM}"
asset="$(sh ci/asset-name.sh)"
files="$(mktemp -d)"
cp "$program_under_test" "$files/$asset"
(cd "$files" && if command -v sha256sum >/dev/null; then sha256sum "$asset"; else shasum -a 256 "$asset"; fi | sed 's/ \*/  /' > SHA256SUMS)
if [ "${OS:-}" = Windows_NT ]; then
  export USER_PATH_BEFORE LOCALAPPDATA
  USER_PATH_BEFORE="$(pwsh -NoProfile -Command '[Environment]::GetEnvironmentVariable("Path", "User")')"
  restore_user_path() { pwsh -NoProfile -Command '[Environment]::SetEnvironmentVariable("Path", $env:USER_PATH_BEFORE, "User")'; }
  trap restore_user_path EXIT
  LOCALAPPDATA="$(cygpath -w "$(mktemp -d)")"
  export THEOBROMINE_BASE_URL="file:///$(cygpath -m "$files")"
  install() { pwsh -NoProfile -Command 'Get-Content -Raw install.ps1 | Invoke-Expression' && powershell -NoProfile -Command 'Get-Content -Raw install.ps1 | Invoke-Expression'; }
  program="$(cygpath -u "$LOCALAPPDATA")/Programs/switchblade-theobromine/switchblade-theobromine.exe"
else
  unset XDG_STATE_HOME
  export HOME="$(mktemp -d)" THEOBROMINE_BASE_URL="file://$files"
  install() { sh < install.sh; }
  program="$HOME/.local/bin/switchblade-theobromine"
fi
install
"$program" status
cmp "$program_under_test" "$program"

echo damaged >> "$files/$asset"
if install; then echo "FAIL: installed a damaged download"; exit 1; fi
cmp "$program_under_test" "$program"
[ "$(ls -A "$(dirname "$program")")" = "$(basename "$program")" ] || { echo "FAIL: left files behind"; ls -A "$(dirname "$program")"; exit 1; }
echo "ok: installer"
