#!/bin/zsh
# Explicit foreground test, separate from the unattended suite.
set -euo pipefail
cd "${0:a:h}/.."
out="$PWD/build/focus-live"
mkdir -p "$out" build/cache
driver="$out/MemoraPasteTest.app"
bundle() {
    local name="$1" app="$out/$1.app"
    mkdir -p "$app/Contents/MacOS"
    cp Resources/Info.plist "$app/Contents/Info.plist"
    local plist="$app/Contents/Info.plist"
    plutil -replace CFBundleIdentifier -string "local.memora.paste-test.$name" "$plist"
    for key in CFBundleName CFBundleExecutable CFBundleDisplayName; do plutil -replace "$key" -string "$name" "$plist"; done
    plutil -remove CFBundleIconFile "$plist"
    cp "$out/$2" "$app/Contents/MacOS/$name"
    codesign --force --sign - "$app"
    codesign --verify --strict "$app"
}
case "${1:-}" in
    --build)
        flags=(-whole-module-optimization -Onone -swift-version 5 -target "$(uname -m)-apple-macosx13.0" -module-cache-path "$PWD/build/cache")
        swiftc "${flags[@]}" -parse-as-library Tests/PasteReceiver.swift -o "$out/receiver"
        swiftc "${flags[@]}" -D PREVIEW -D PASTE_FOCUS_TESTS Sources/*.swift Tests/PasteFocus.swift -o "$out/driver"
        bundle ReceiverA receiver
        bundle ReceiverB receiver
        bundle MemoraPasteTest driver
        ;;
    --check|--run)
        log=$(mktemp "$out/session.XXXXXX")
        open -g -n -W --stdout "$log" --stderr "$log.err" "$driver" --args "$1"
        cat "$log" "$log.err"
        if [[ "$1" == "--run" ]]; then grep -Eq '^PASS (direct paste and focus|focus and fallback, direct paste requires Accessibility)$' "$log"
        else grep -q '^Accessibility trusted:' "$log"; fi
        ;;
    *) echo "Use --build, --check, or --run (takes keyboard focus briefly)"; exit 2 ;;
esac
