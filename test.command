#!/bin/zsh
set -eu
cd "${0:a:h}"
mkdir -p build
minimum=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)
flags=(-whole-module-optimization -Onone -swift-version 5 -target "$(uname -m)-apple-macosx$minimum" -module-cache-path "$PWD/build/cache")
swiftc "${flags[@]}" Sources/InstanceLock.swift Tests/InstanceLockTest.swift -o build/test-instance-lock
build/test-instance-lock
swiftc "${flags[@]}" -D PREVIEW Sources/UpdateChecker.swift Tests/UpdateTests.swift -o build/test-updates
build/test-updates
swiftc "${flags[@]}" Sources/SearchIndex.swift Sources/SmartContent.swift Sources/History.swift Sources/Vault.swift Tests/ArchiveTest.swift -o build/test-archive
build/test-archive
swiftc "${flags[@]}" Sources/SearchIndex.swift Sources/SmartContent.swift Sources/History.swift Sources/Clipboard.swift Tests/Test.swift -o build/test-history
swiftc "${flags[@]}" -D PREVIEW Sources/*.swift Tools/Preview.swift -o build/preview
build/test-history --private-board
build/preview
swiftc "${flags[@]}" -D PREVIEW Sources/*.swift Tests/Daily.swift -o build/test-daily
build/test-daily
swiftc "${flags[@]}" -D PREVIEW Sources/*.swift Tests/LibraryTest.swift -o build/test-library
build/test-library
swiftc "${flags[@]}" -D PREVIEW Sources/*.swift Tests/RecoveryTests.swift -o build/test-recovery
build/test-recovery
swiftc "${flags[@]}" -D PREVIEW Sources/*.swift Tests/EverydayTests.swift -o build/test-everyday
build/test-everyday
if [[ "${1:-}" == "--panel" ]]; then
    swiftc "${flags[@]}" -D PREVIEW Sources/*.swift Tests/SystemShotTests.swift -o build/test-system-shots
    build/test-system-shots
    driver=build/test-panel
    extra=()
    if [[ "${2:-}" == "--isolated" ]]; then
        driver=build/test-panel-isolated
        extra=(-D ISOLATED_TESTS Tests/IsolatedWindows.swift)
    fi
    swiftc "${flags[@]}" -D PREVIEW Sources/*.swift "${extra[@]}" Tests/Panel.swift -o "$driver"
    "$driver"
    if [[ "${2:-}" == "--interactive" || "${2:-}" == "--isolated" ]]; then
        "$driver" --interactive --daily-only
        "$driver" --interactive --library-only
        "$driver" --interactive
    fi
fi
