#!/usr/bin/env bash
set -euo pipefail
target=${1:?Rust target required}
bundle=src-tauri/target/$target/release/bundle
mkdir -p dist
case "$target" in
  aarch64-apple-darwin|x86_64-apple-darwin)
    arch=arm64
    if [[ "$target" == x86_64-* ]]; then arch=x86_64; fi
    npm run tauri -- build --target "$target" --bundles app --ci -- --locked
    app="$bundle/macos/Port Hunter.app"
    codesign --verify --strict "$app"
    lipo -verify_arch "$arch" "$app/Contents/MacOS/porthunter"
    ditto -c -k --keepParent "$app" "dist/PortHunter-macOS-$arch.zip"
    ;;
  x86_64-unknown-linux-gnu)
    npm run tauri -- build --target "$target" --bundles deb,appimage --ci -- --locked
    cp "$bundle"/deb/*.deb dist/PortHunter-linux-x86_64.deb
    cp "$bundle"/appimage/*.AppImage PortHunter.AppImage
    chmod 755 PortHunter.AppImage
    tar -czf dist/PortHunter-linux-x86_64.tar.gz PortHunter.AppImage
    tar -tvzf dist/PortHunter-linux-x86_64.tar.gz | grep '^-rwx'
    mv PortHunter.AppImage dist/
    ;;
  *) exit 2;;
esac
