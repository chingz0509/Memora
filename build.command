#!/bin/zsh
set -eu
cd "${0:a:h}"
dest="${1:-build}/Memora.app/Contents"
mkdir -p build/cache
mkdir -p "$dest/MacOS" "$dest/Resources"
flags=(-swift-version 5 -target arm64-apple-macosx14.0 -module-cache-path "$PWD/build/cache")
cp Resources/Fuji.png Resources/Enoden.png Resources/Memora.icns "$dest/Resources/"
cp Resources/Info.plist "$dest/"
swiftc "${flags[@]}" -O Sources/*.swift -o "$dest/MacOS/Memora"
codesign --force --sign - "$dest/.."
codesign --verify --strict "$dest/.."
echo "${dest:h}"
