#!/bin/zsh
set -euo pipefail
cd "${0:a:h}"
dest="${1:-build}/Memora.app/Contents"
mkdir -p build/cache "$dest/MacOS" "$dest/Resources"
minimum=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)
parts=$(mktemp -d "$PWD/build/slices.XXXXXX")
flags=(-module-name Memora -swift-version 5 -module-cache-path "$PWD/build/cache" -O)
for cpu in arm64 x86_64; do
    swiftc "${flags[@]}" -target "$cpu-apple-macosx$minimum" Sources/*.swift -o "$parts/$cpu"
    xcrun vtool -show-build "$parts/$cpu" | awk -v target="$minimum" '
        $1 == "minos" && $2 == target { found = 1 }
        END { exit !found }'
done
xcrun lipo -create "$parts/arm64" "$parts/x86_64" -output "$parts/Memora"
architectures=$(xcrun lipo -archs "$parts/Memora")
for cpu in arm64 x86_64; do
    [[ " $architectures " == *" $cpu "* ]] || { echo "Missing $cpu" >&2; exit 1; }
done
cp Resources/Fuji.png Resources/Enoden.png Resources/Memora.icns "$dest/Resources/"
cp Resources/Info.plist "$dest/"
mv "$parts/Memora" "$dest/MacOS/Memora"
codesign --force --sign "${MEMORA_SIGNING_IDENTITY:--}" "$dest/.."
codesign --verify --strict --all-architectures "$dest/.."
echo "${dest:h} · Universal · macOS $minimum+"
