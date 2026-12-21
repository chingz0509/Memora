#!/bin/zsh
# Foreground integration tests, deliberately separate from the unattended suite.
set -euo pipefail
if [[ ( "${1:-}" != --interactive && "${1:-}" != --isolated ) || $# -gt 2 ]]; then
    print -ru2 -- "Usage: zsh Tests/Launch.command --interactive|--isolated [hidden|fresh|restart|resume|upgrade|conflict]"
    print -ru2 -- "This test opens windows. Run zsh test.command --panel for an offscreen check."
    exit 2
fi
case "${2:-all}" in
    all) modes=(hidden fresh restart resume upgrade conflict) ;;
    restart) modes=(fresh restart) ;;
    hidden|fresh|resume|upgrade|conflict) modes=("$2") ;;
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
extra=()
if [[ "$1" == --isolated ]]; then extra=(-D ISOLATED_TESTS Tests/IsolatedWindows.swift); fi
swiftc "${extra[@]}" -D LAUNCH_TESTS -whole-module-optimization -Onone -swift-version 5 -target "$(uname -m)-apple-macosx$minimum" \
    -module-cache-path "$PWD/build/cache" Sources/*.swift Tests/LaunchTests.swift -o "$contents/MacOS/MemoraLaunchTests"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
for mode in "${modes[@]}"; do
    launchFlags=(-n -W)
    if [[ "$mode" == hidden || "$1" == --isolated ]]; then launchFlags+=(-g); fi
    if [[ "$mode" == hidden ]]; then launchFlags+=(-j); fi
    open "${launchFlags[@]}" --stdout "$work/$mode.log" --stderr "$work/$mode.err" "$app" --args "$mode"
    cat "$work/$mode.log"
    if ! grep -q "^$mode PASSED" "$work/$mode.log"; then
        head -6 "$work/$mode.err"
        echo "Launch test failed, see $work"
        exit 1
    fi
done
echo "Launch tests passed. Logs in $work"
