# Repository Guidelines

## Product scope

- Keep Memora single-device and local-first. Sync and AI integrations are out of scope for current iterations.
- Preserve the opt-in recording flow and the user's chosen storage scope. Keep macOS 13 compatibility and the universal arm64 and x86_64 build.
- Use concise Simplified Chinese labels that tell users what they can do. Check relevant empty, paused, and populated states when changing a flow.

## Code boundaries

- Fix root causes at the owning boundary. Check callers and related entry points before changing behavior. Keep SwiftUI views focused on presentation and actions. Reuse existing feature logic.
- Route clipboard format conversion through `Clipboard.swift` and app-controlled writes through `ClipboardActions.swift`. Keep preview text and rich formats tied to their originating pasteboard item. Check the pasteboard revision before deferred paste or clear.
- Use the same cleanup plan for confirmation and execution. If a limit change would remove a different record, request fresh confirmation.
- Keep existing preferences, archives, and backups readable. Verify older data when changing a persisted format or its migration.
- Keep agent-facing docs and comments brief. Record project-specific invariants and decisions the code cannot explain by itself.

## Verification

- Use `zsh test.command` for behavior changes. Add a regression case only when an existing test misses a meaningful behavior change or failure.
- Use `zsh test.command --panel` for panel or layout changes. Check changed UI states with screenshots using sample data. Run the foreground checks when the change depends on real focus, shortcuts, or launch behavior and the desktop is available. See [development notes](docs/development.en.md).
- For a fresh app build, run `zsh build.command build/verify` or use another separate path under `build/`. Report the checks run and any relevant gaps.

## Automated changes

- Use synthetic clipboard data, a private pasteboard, and temporary archives in automated tests. Keep real clipboard contents, user data, keys, and private screenshots out of commits and logs.
- Keep commits focused. Verify and report the final commit or PR and the checks that passed. Publish releases, merge PRs, or replace installed builds only when requested.
