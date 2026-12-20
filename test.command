#!/bin/zsh
set -eu
cd "${0:a:h}"
mkdir -p build
minimum=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)
flags=(-swift-version 5 -target "$(uname -m)-apple-macosx$minimum" -module-cache-path "$PWD/build/cache")
swiftc "${flags[@]}" Sources/InstanceLock.swift Tests/InstanceLockTest.swift -o build/test-instance-lock
build/test-instance-lock
swiftc "${flags[@]}" -D PREVIEW Sources/UpdateChecker.swift Tests/UpdateTests.swift -o build/test-updates
build/test-updates
swiftc "${flags[@]}" Sources/History.swift Sources/Vault.swift Tests/ArchiveTest.swift -o build/test-archive
build/test-archive
swiftc "${flags[@]}" Sources/History.swift Sources/Clipboard.swift Tests/Test.swift -o build/test-history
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
    swiftc "${flags[@]}" -D PREVIEW Sources/*.swift Tests/Panel.swift -o build/test-panel
    build/test-panel
    if [[ "${2:-}" == "--interactive" ]]; then
        build/test-panel --interactive --daily-only
        build/test-panel --interactive --library-only
        build/test-panel --interactive
    fi
fi
