#!/bin/zsh
# Foreground integration tests, deliberately separate from the unattended suite.
set -euo pipefail
if [[ "${1:-}" != --interactive || $# -gt 2 ]]; then
    print -ru2 -- "Usage: zsh Tests/Launch.command --interactive [hidden|fresh|restart|resume|upgrade|conflict|silent]"
    print -ru2 -- "This test opens windows. Run zsh test.command --panel for an offscreen check."
    exit 2
fi
case "${2:-all}" in
    all) modes=(hidden fresh restart resume upgrade conflict silent) ;;
    restart) modes=(fresh restart) ;;
    hidden|fresh|resume|upgrade|conflict|silent) modes=("$2") ;;
    *) print -ru2 -- "Unknown launch scenario: $2"; exit 2 ;;
esac
cd "$(dirname "$0")/.."
mkdir -p build/cache
work=$(mktemp -d "$PWD/build/launch.XXXXXX")
app="$work/MemoraLaunchTests.app"
contents="$app/Contents"
# Keep logs without leaving runnable test apps for Launch Services to discover.
trap 'if [[ -d "$app" ]]; then mv "$app" "$work/test-bundle"; fi' EXIT
mkdir -p "$contents"/{MacOS,Resources}
cp Resources/{Fuji.png,Enoden.png,Memora.icns} "$contents/Resources/"
cp Resources/Info.plist "$contents/"
plutil -replace CFBundleIdentifier -string "local.memora.launch-test.$(uuidgen)" "$contents/Info.plist"
plutil -replace CFBundleName -string MemoraLaunchTests "$contents/Info.plist"
plutil -replace CFBundleDisplayName -string MemoraLaunchTests "$contents/Info.plist"
plutil -replace CFBundleExecutable -string MemoraLaunchTests "$contents/Info.plist"
minimum=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)
swiftc -D LAUNCH_TESTS -swift-version 5 -target "$(uname -m)-apple-macosx$minimum" \
    -module-cache-path "$PWD/build/cache" Sources/*.swift Tests/LaunchTests.swift -o "$contents/MacOS/MemoraLaunchTests"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
for mode in "${modes[@]}"; do
    launchFlags=(-n -W)
    if [[ "$mode" == hidden ]]; then launchFlags+=(-g -j); fi
    open "${launchFlags[@]}" --stdout "$work/$mode.log" --stderr "$work/$mode.err" "$app" --args "$mode"
    cat "$work/$mode.log"
    if ! grep -q "^$mode PASSED" "$work/$mode.log"; then
        head -6 "$work/$mode.err"
        echo "Launch test failed, see $work"
        exit 1
    fi
done
echo "Launch tests passed. Logs in $work"
