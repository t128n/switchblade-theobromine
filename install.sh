#!/bin/sh
# Installs the Theobromine helper program for macOS or Linux into ~/.local/bin,
# one of the folders where Switchblade looks for programs.
set -eu

main() {
  base="${THEOBROMINE_BASE_URL:-https://github.com/t128n/switchblade-theobromine/releases/latest/download}"
  case "$(uname -s)/$(uname -m)" in
    Darwin/arm64) asset=switchblade-theobromine-macos-arm64 ;;
    Linux/x86_64) asset=switchblade-theobromine-linux-x86_64 ;;
    Linux/aarch64 | Linux/arm64) asset=switchblade-theobromine-linux-arm64 ;;
    *) echo "There is no build for $(uname -sm). See the README to build it yourself." >&2; exit 1 ;;
  esac

  bin="$HOME/.local/bin"
  mkdir -p "$bin"
  # Inside the target folder, so the last step is an atomic rename.
  tmp="$(mktemp -d "$bin/.theobromine.XXXXXX")"
  trap 'rm -rf "$tmp"' EXIT

  curl -fsSL --retry 3 -o "$tmp/$asset" "$base/$asset"
  curl -fsSL --retry 3 -o "$tmp/SHA256SUMS" "$base/SHA256SUMS"
  (
    cd "$tmp"
    grep " $asset\$" SHA256SUMS > expected
    if command -v sha256sum > /dev/null; then sha256sum -c expected; else shasum -a 256 -c expected; fi
  ) > /dev/null || { echo "The download is damaged. Nothing was installed." >&2; exit 1; }

  chmod 755 "$tmp/$asset"
  "$tmp/$asset" help > /dev/null || { echo "The program does not run on this system. Nothing was installed." >&2; exit 1; }
  # A running older version would not understand the new one.
  if [ -x "$bin/switchblade-theobromine" ]; then "$bin/switchblade-theobromine" off > /dev/null 2>&1 || true; fi
  mv -f "$tmp/$asset" "$bin/switchblade-theobromine"
  echo "Installed $bin/switchblade-theobromine"
}

main
