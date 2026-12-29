#!/bin/sh
set -eu
: "${PREBUILT:?a release needs the helpers for every system; merge the release pull request instead}"
grep -qx "version = \"$REL_VERSION\"" switchblade.toml
rm -rf dist
mkdir dist
for name in macos-arm64 linux-x86_64 linux-arm64 windows-x86_64.exe; do
  cp "$PREBUILT/switchblade-theobromine-$name" dist/
done
(cd dist && sha256sum switchblade-theobromine-* > SHA256SUMS)
cp switchblade.toml install.sh install.ps1 dist/
