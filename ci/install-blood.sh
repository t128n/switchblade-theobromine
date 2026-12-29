#!/usr/bin/env bash
# Installs the pinned Blood release and puts it on PATH for later CI steps.
set -euo pipefail
VERSION=0.0.25
case "$(uname -s)/$(uname -m)" in
  Darwin/arm64) NAME=macos-arm64.tar.gz SHA=d480f13c805a11a829297fd5dcc9cb0cef71fbcbbacae87725dd3edaabdbe566 ;;
  Linux/x86_64) NAME=linux-x86_64.tar.gz SHA=0c5e90877eda2a174500dbe02f37b35b0c5e771a7e60919b3eb42cb517fd7e84 ;;
  Linux/aarch64) NAME=linux-arm64.tar.gz SHA=68a0dd09f4386ee8a39c4120857e015fc94afa1830ca98341bb7a0fb294b2249 ;;
  MINGW*/x86_64) NAME=windows-x86_64.zip SHA=5a1b0c39c73243f5371d05e60f9f9880255f1d8e3b5069a86c4c77f4bf81b914 ;;
  *) echo "unsupported system: $(uname -sm)" >&2; exit 1 ;;
esac
DEST="$RUNNER_TEMP/blood"
[ "${RUNNER_OS:-}" = Windows ] && DEST="$(cygpath -u "$DEST")"
mkdir -p "$DEST" && cd "$DEST"
curl -fsSL --retry 3 -o "$NAME" "https://github.com/anomalyco/blood/releases/download/v$VERSION/blood-$VERSION-$NAME"
if command -v sha256sum >/dev/null; then echo "$SHA  $NAME" | sha256sum -c -; else echo "$SHA  $NAME" | shasum -a 256 -c -; fi
if [ "${RUNNER_OS:-}" = Windows ]; then
  /c/Windows/System32/tar.exe -xf "$NAME"
  cygpath -w "$DEST/bin" >> "$GITHUB_PATH"
  echo "BLOOD_STD_STORE=$(cygpath -w "$DEST/share/blood/std-store")" >> "$GITHUB_ENV"
  echo "BLOOD_CC=C:\\Program Files\\LLVM\\bin\\clang.exe" >> "$GITHUB_ENV"
  echo 'C:\Program Files\LLVM\bin' >> "$GITHUB_PATH"
else
  tar -xzf "$NAME"
  echo "$DEST" >> "$GITHUB_PATH"
fi
