#!/bin/zsh
set -euo pipefail
cd "${0:a:h}"

fail() {
    print -ru2 -- "$*"
    exit 1
}

mode="${1:---signed}"
(( $# <= 1 )) || fail "Usage: zsh build.command [--signed|--install|--adhoc]"
case "$mode" in
    --signed|--install|--adhoc) ;;
    *) fail "Usage: zsh build.command [--signed|--install|--adhoc]" ;;
esac

bundle_id=$(plutil -extract CFBundleIdentifier raw Resources/Info.plist)
if [[ "$mode" == --adhoc ]]; then
    parent="$PWD/build/adhoc"
    signing=(--sign -)
else
    identity="${MEMORA_SIGNING_IDENTITY:-}"
    [[ "$identity" == 'Developer ID Application: '* ]] ||
        fail "Set MEMORA_SIGNING_IDENTITY to the project's Developer ID Application certificate name."
    identities=$(security find-identity -v -p codesigning)
    [[ "$identities" == *"\"$identity\""* ]] ||
        fail "The configured Developer ID Application certificate and private key are not available."
    signing=(--sign "$identity" --options runtime --timestamp)
    parent="$PWD/build/signed"
    if [[ "$mode" == --install ]]; then parent=/Applications; fi
fi

mkdir -p build/cache "$parent"
app="$parent/Memora.app"
staging=$(mktemp -d "$parent/.memora-build.XXXXXX")
previous="$staging/previous.app"
published=0
cleanup() {
    if (( !published )) && [[ -d "$previous" ]]; then
        if [[ -e "$app" || -L "$app" ]] || ! mv "$previous" "$app"; then
            print -ru2 -- "The previous app is available at $previous."
            return
        fi
    fi
    rm -rf -- "$staging"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

candidate="$staging/Memora.app"
contents="$candidate/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
minimum=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)
flags=(-module-name Memora -swift-version 5 -module-cache-path "$PWD/build/cache" -O)
for cpu in arm64 x86_64; do
    swiftc "${flags[@]}" -target "$cpu-apple-macosx$minimum" Sources/*.swift -o "$staging/$cpu"
    xcrun vtool -show-build "$staging/$cpu" | awk -v target="$minimum" '
        $1 == "minos" && $2 == target { found = 1 }
        END { exit !found }'
done
exe="$contents/MacOS/Memora"
xcrun lipo -create "$staging/arm64" "$staging/x86_64" -output "$exe"
architectures=$(xcrun lipo -archs "$exe")
for cpu in arm64 x86_64; do
    [[ " $architectures " == *" $cpu "* ]] || fail "Missing architecture: $cpu"
done
cp Resources/Fuji.png Resources/Enoden.png Resources/Memora.icns "$contents/Resources/"
cp Resources/Info.plist "$contents/"
codesign --force "${signing[@]}" "$candidate"
codesign --verify --strict --all-architectures "$candidate"

zmodload zsh/system
: >> "$parent/.memora-build.lock"
zsystem flock -t 0 -f build_lock "$parent/.memora-build.lock" ||
    fail "Another Memora build is being installed in $parent."
if [[ "$mode" == --install ]] && pgrep -xq Memora; then fail "Quit Memora before installing an update."; fi
if [[ -e "$app" || -L "$app" ]]; then
    [[ ! -L "$app" && -d "$app" ]] || fail "Unexpected destination: $app"
    if [[ "$mode" != --adhoc ]]; then
        installed_id=$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")
        [[ "$installed_id" == "$bundle_id" ]] || fail "A different app is installed at $app."
        signature=$(codesign --display --verbose=2 "$app" 2>&1)
        if [[ $'\n'"$signature"$'\n' != *$'\nSignature=adhoc\n'* ]]; then
            requirement=$(codesign --display --requirements - "$app" 2>&1 | sed -n 's/^designated => //p')
            [[ -n "$requirement" ]] || fail "The previous Memora build has no signing requirement."
            codesign --verify --strict --all-architectures -R "=$requirement" "$candidate" ||
                fail "This build does not match the previous Memora signing identity."
        fi
    fi
    mv "$app" "$previous"
fi
mv "$candidate" "$app"
published=1
print -r -- "$app · Universal · macOS $minimum+"
