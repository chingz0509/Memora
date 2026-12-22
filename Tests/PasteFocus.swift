import AppKit

// Run via PasteFocus.command. These checks briefly require genuine window focus.
@main @MainActor struct PasteFocus {
    struct Failure: Error { let reason: String }
    static func check(_ ok: Bool, _ reason: String) throws {
        if !ok { throw Failure(reason: reason) }
    }
    static func pause(_ ms: Int) async {
        try? await Task.sleep(for: .milliseconds(ms))
    }
    static func wait(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<50 {
            if condition() { return true }
            await pause(20)
        }
        return condition()
    }

    static func main() {
        setbuf(stdout, nil)
        let trusted = CGPreflightPostEventAccess()
        print("Accessibility trusted:", trusted)
        guard CommandLine.arguments.dropFirst() == ["--run"] else { return }
        // PREVIEW resolves sample assets relative to the repository.
        let root = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard FileManager.default.changeCurrentDirectoryPath(root.path),
              FileManager.default.fileExists(atPath: "Resources/Info.plist") else { return }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let model = Controller()
        model.pasteboard = .withUniqueName()
        model.demo = false
        model.history = History()
        model.prefs.silentLaunch = true
        model.prefs.storage = .session
        model.prefs.paste = true
        model.insertClip(.plain("Memora 测试 42", from: "Fixture"))
        app.delegate = model
        Task { @MainActor in
            do {
                try check(await wait { model.panel != nil }, "controller launch")
                model.status.isVisible = false
                try await exercise(model, trusted: trusted)
                print(trusted ? "PASS direct paste and focus" : "PASS focus and fallback, direct paste requires Accessibility")
                exit(0)
            } catch {
                print("FAIL", error)
                exit(1)
            }
        }
        withExtendedLifetime(model) { app.run() }
    }

    static func exercise(_ model: Controller, trusted: Bool) async throws {
        let workspace = NSWorkspace.shared
        let board = model.pasteboard
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        let base = Bundle.main.bundleURL.deletingLastPathComponent()
        guard let original = workspace.frontmostApplication, let panel = model.panel else {
            throw Failure(reason: "no previous application")
        }
        func state(_ name: String) -> String {
            (try? String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)) ?? ""
        }
        var receivers: [NSRunningApplication] = []
        defer {
            model.dismiss()
            if let current = workspace.frontmostApplication, receivers.contains(current), !original.isTerminated {
                original.activate(options: [.activateIgnoringOtherApps])
            }
            for app in receivers { app.terminate() }
            board.releaseGlobally()
            try? FileManager.default.removeItem(at: dir)
        }
        for name in ["A", "B"] {
            let url = base.appendingPathComponent("Receiver" + name + ".app")
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            config.createsNewApplicationInstance = true
            config.arguments = [name, dir.path, board.name.rawValue]
            let app = try await workspace.openApplication(at: url, configuration: config)
            try check(app.bundleURL?.standardizedFileURL == url.standardizedFileURL, "unexpected receiver")
            receivers.append(app)
            try check(await wait { !state(name).isEmpty }, "receiver startup " + name)
        }
        model.pasteTestTargets = receivers
        let a = receivers[0], b = receivers[1]
        func activate(_ app: NSRunningApplication, _ name: String, from previous: NSRunningApplication) async throws {
            try check(workspace.frontmostApplication == previous, "user changed application")
            try check(app.activate(options: [.activateIgnoringOtherApps]), "could not activate " + name)
            try check(await wait { workspace.frontmostApplication == app && state(name).hasPrefix("ready ") },
                      "editor not focused " + name + " " + state(name))
        }
        func openPanel(_ app: NSRunningApplication) async throws {
            try check(workspace.frontmostApplication == app, "target changed before opening")
            model.show()
            let focused = await wait { panel.isKeyWindow && panel.isVisible && !model.settlingPanel }
            try check(focused, "panel focus failed (visible \(panel.isVisible), key \(panel.isKeyWindow), active \(NSApp.isActive), receiver active \(workspace.frontmostApplication == app), settling \(model.settlingPanel))")
            try check(model.destination == app && model.ownsForeground, "panel lost original target")
        }
        func useReturn(_ app: NSRunningApplication, _ name: String, keep: Bool) async throws {
            model.keepOpen = keep
            try await openPanel(app)
            try check(panel.attachedSheet == nil && model.destination == app && model.ownsForeground, "unexpected focus")
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
            let before = board.changeCount
            NSApp.sendEvent(event)
            await pause(290)
            let result = state(name)
            print("Return", name, "keep", keep, "panel visible", panel.isVisible, "key", panel.isKeyWindow,
                  "editor", result, "feedback", model.feedback.message ?? "-")
            if !trusted {
                try check(board.changeCount == before && panel.isVisible, "blocked paste modified clipboard or dismissed panel")
                guard let sheet = panel.attachedSheet else { throw Failure(reason: "no permission sheet") }
                func button(_ view: NSView, title: String) -> NSButton? {
                    if let b = view as? NSButton, b.title == title { return b }
                    for child in view.subviews {
                        if let b = button(child, title: title) { return b }
                    }
                    return nil
                }
                let title = keep ? "取消" : "这次仅复制"
                guard let root = sheet.contentView, let action = button(root, title: title) else {
                    throw Failure(reason: "missing action " + title)
                }
                action.performClick(nil)
                try check(await wait { panel.attachedSheet == nil }, "sheet did not close")
                if keep {
                    try check(await wait { panel.isKeyWindow }, "cancel did not return focus to the panel")
                    try check(board.changeCount == before && panel.isVisible, "cancel changed clipboard or dismissed panel")
                    model.dismiss()
                } else {
                    try check(await wait { board.string(forType: .string) == "Memora 测试 42" && !panel.isVisible }, "copy once failed")
                }
                print("PASS", title)
                let returned = await wait { workspace.frontmostApplication == app && state(name) == "ready empty" }
                try check(returned, "after dismissal: \(state(name)), driver active \(NSApp.isActive)")
                try check(model.prefs.directPaste, "fallback changed preferences")
                return
            }
            try check(board.string(forType: .string) == "Memora 测试 42", "private board contents")
            try check(!panel.isKeyWindow && panel.isVisible == keep && workspace.frontmostApplication == app,
                      "panel failed to return focus")
            try check(await wait { state(name) == (trusted ? "ready received" : "ready empty") },
                      "editor focus or paste failed: " + state(name))

        }
        for _ in 0..<20 {
            if CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) > 2,
               CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown) > 1 { break }
            await pause(200)
        }
        try check(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) > 2 &&
                  CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown) > 1,
                  "desktop busy, stopped before activation")
        try await activate(a, "A", from: original)
        try await openPanel(a)
        try await activate(b, "B", from: .current)
        try check(await wait { !panel.isVisible }, "switching from A to B left panel visible")
        print("PASS A → panel → B, automatic dismissal")
        try await useReturn(b, "B", keep: false)
        try await activate(a, "A", from: b)
        try await useReturn(a, "A", keep: true)
        if !trusted { try await openPanel(a) }
        try await activate(b, "B", from: trusted ? a : .current)
        try check(await wait { model.destination == b }, "pinned panel retained old destination")
        try check(panel.isVisible && !panel.isKeyWindow, "pinned panel interfered with app switch")
        print("PASS pinned panel preserved focus across switch")
    }
}
