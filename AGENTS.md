# Memora Guidelines

- Keep Memora local-first and single-device. Sync and AI integrations are out of scope. Preserve recording opt-in, the chosen storage scope, macOS 13 support, and compatibility with existing user data.
- Fix root causes at the owning boundary. Check related callers before changing shared behavior. Keep agent docs and comments brief.
- Use `Clipboard.swift` and `ClipboardActions.swift` for clipboard I/O. Keep preview text and rich formats on the same pasteboard item and guard deferred actions by revision.
- Use one plan for cleanup confirmation and execution. Ask again if the planned removals change.
- Add tests only for meaningful gaps. Review UI changes with concise Simplified Chinese copy and screenshots using sample data. Follow the [development notes](docs/development.en.md) for isolated builds and tests.
