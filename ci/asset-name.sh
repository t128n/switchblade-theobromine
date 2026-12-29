#!/bin/sh
# Prints the release file name of the helper for this system. install.sh and install.ps1 use the same names.
set -eu
case "$(uname -s)/$(uname -m)" in
  Darwin/arm64) echo switchblade-theobromine-macos-arm64 ;;
  Linux/x86_64) echo switchblade-theobromine-linux-x86_64 ;;
  Linux/aarch64) echo switchblade-theobromine-linux-arm64 ;;
  MINGW*/x86_64) echo switchblade-theobromine-windows-x86_64.exe ;;
  *) echo "no release build for $(uname -sm)" >&2; exit 1 ;;
esac
