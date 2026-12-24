#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="../Port Hunter.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources" ../../work
if ! command -v rustc >/dev/null; then
  for compiler in ../../work/rustup/toolchains/stable-*/bin/rustc; do
    if [[ -x "$compiler" ]]; then export PATH="$PWD/$(dirname "$compiler"):$PATH"; break; fi
  done
fi
iconset="../../work/PortHunter.iconset"
mkdir -p "$iconset"
swift Icon.swift "$iconset"
iconutil -c icns "$iconset" -o "$app/Resources/PortHunter.icns"
clang -O2 -c identity.c -o ../../work/identity.o
rustc --edition=2021 -C link-arg=../../work/identity.o --test core.rs -o ../../work/tests
../../work/tests
rustc --edition=2021 --crate-type staticlib -O core.rs -o ../../work/libhunter.a
swiftc -O -module-cache-path ../../work/modules -parse-as-library -import-objc-header api.h App.swift ../../work/libhunter.a ../../work/identity.o -o "$app/MacOS/Hunter"
cp Info.plist "$app/Info.plist"
plutil -lint "$app/Info.plist"
codesign --force --sign - "../Port Hunter.app"
codesign --verify --strict "../Port Hunter.app"
