import AppKit
import Carbon.HIToolbox
import CryptoKit

// Run only in the disposable, independently identified app created by Launch.command.
// Use the production application delegate, Carbon handler and NSStatusBarButton.
@main struct LaunchTests {
    @MainActor static func main() throws {
        setbuf(stdout, nil)
        guard let domain = Bundle.main.bundleIdentifier, domain.hasPrefix("local.memora.launch-test."),
              CommandLine.arguments.count == 2 else { fatalError("Use Tests/Launch.command") }
        let mode = CommandLine.arguments[1]
        #if ISOLATED_TESTS
        let app = IsolatedApplication.shared
        IsolatedWindows.configure(app)
        #else
        let app = NSApplication.shared
        #endif
        app.setActivationPolicy(.accessory)
        let defaults = UserDefaults.standard
        let board = NSPasteboard.withUniqueName()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let key = SymmetricKey(size: .bits256)
        let archive = Archive(url: folder.appendingPathComponent("fixture.enc")) { _ in key }
        let model = Controller(archive: archive)
        model.pasteboard = board
        let initial = board.changeCount
        var blocker: EventHotKeyRef?
        switch mode {
        case "fresh", "hidden":
            precondition(defaults.data(forKey: Preferences.name) == nil)
        case "restart":
            let saved = Preferences.read()
            precondition(saved.started && saved.customPanelKey?.code == kVK_ANSI_K)
        case "resume":
            var saved = Preferences(started: true)
            saved.customPanelKey = RecordedKey.make(code: kVK_ANSI_K, flags: [.command,.option,.control,.shift])
            saved.save()
        case "upgrade":
            let raw = Data(#"{"started":true,"persist":true,"days":7,"limit":100,"resume":false,"manuallyPaused":true,"paste":false,"shortcut":1,"excluded":{},"captureShortcut":3}"#.utf8)
            defaults.set(raw, forKey: Preferences.name)
            var item = Clip.plain("upgrade sample", from: "Test")
            item.star = true
            try archive.save([item])
        case "conflict":
            var saved = Preferences()
            saved.customPanelKey = RecordedKey.make(code: kVK_ANSI_J, flags: [.command,.option,.control,.shift])
            saved.save()
            #if ISOLATED_TESTS
            let key = IsolatedWindows.panelKey
            #else
            let key = saved.hotkey
            #endif
            let status = RegisterEventHotKey(UInt32(key.1), UInt32(key.2),
                EventHotKeyID(signature: 0x54455354, id: 10), GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &blocker)
            precondition(status == noErr && blocker != nil)
        default: fatalError("Invalid scenario")
        }
        app.delegate = model
        Task { @MainActor in
            @MainActor func wait(_ ms: UInt64 = 330) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }
            for _ in 0..<80 where model.panel == nil { await wait(50) }
            guard let panel = model.panel, let button = model.status?.button else { fatalError("App did not launch") }
            @MainActor func check(_ label: String) {
                print(mode, label, "visible", panel.isVisible, "key", panel.isKeyWindow, "hidden", app.isHidden,
                      "on screen", panel.occlusionState.contains(.visible), "shortcut", model.shortcut)
                #if ISOLATED_TESTS
                precondition(!app.isHidden && IsolatedWindows.acceptsInput(panel), label)
                #else
                precondition(panel.isVisible && !app.isHidden && panel.isKeyWindow && panel.occlusionState.contains(.visible), label)
                #endif
                precondition(NSScreen.screens.contains { $0.visibleFrame.contains(panel.frame) })
            }
            @MainActor func loseFocus() {
                #if ISOLATED_TESTS
                // No system key window exists here. Exercise the real delegate
                // callback and deferred dismissal without taking desktop focus.
                model.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification, object: panel))
                #else
                panel.orderOut(nil)
                panel.orderFrontRegardless()
                #endif
            }
            @MainActor func statusClick() {
                precondition(button.sendAction(button.action!, to: button.target))
            }
            await wait(650)
            check("initial panel")
            let records = ["resume", "restart"].contains(mode)
            precondition(model.recording == records && board.changeCount == initial)
            if records { precondition(model.timer != nil) }
            if mode == "resume" {
                precondition(model.timer != nil && model.history.clips.isEmpty)
                print("Recording starts automatically after setup")
            }
            if let blocker {
                precondition(!model.shortcut && model.hotKey == nil && !model.shortcutWarning.isEmpty)
                precondition(button.toolTip?.contains("不可用") == true)
                UnregisterEventHotKey(blocker)
                if mode == "conflict" {
                    model.retryPanelKey()
                    precondition(model.shortcut && model.shortcutWarning.isEmpty)
                    model.feedback.hideMessage()
                    model.dismiss()
                    await wait()
                    sendPanelHotKey()
                    await wait()
                    check("recovered shortcut")
                }
            }
            if mode == "fresh" || mode == "hidden" {
                precondition(model.demo && !model.prefs.started && model.timer == nil && model.captureHotKey == nil)
                precondition(model.prefs.hotkey.0 == "⇧⌘V")
                precondition(!model.choose(model.visible[0]) && board.changeCount == initial)
                if mode == "fresh" && !model.shortcut {
                    precondition(!model.shortcutWarning.isEmpty)
                    print("Default key occupied, using a test combination")
                    model.setCombination(RecordedKey.make(code: kVK_ANSI_K, flags:[.control,.option,.command,.shift]), for: .panel)
                }
            }
            if mode == "upgrade" {
                precondition(!model.demo && !model.locked && !model.recording && !model.prefs.directPaste && model.captureHotKey == nil)
                precondition(model.history.clips.count == 1 && model.history.clips.first?.star == true)
            }
            if mode == "fresh" {
                precondition(model.shortcut && model.hotKey != nil && model.installedHandler)
                model.dismiss()
                await wait()
                sendPanelHotKey()
                await wait()
                check("Carbon panel event")
                let hotKeyFrame = panel.frame
                let hotKeyScreen = panel.screen
                sendPanelHotKey()
                await wait()
                precondition(!panel.isVisible)
                statusClick()
                await wait(35)
                model.applicationDidResignActive(Notification(name: NSApplication.didResignActiveNotification, object: app))
                await wait()
                check("menu bar after transient deactivation")
                if panel.screen == hotKeyScreen {
                    precondition(panel.frame == hotKeyFrame, "Menu bar and shortcut must use the same panel position")
                }
                statusClick()
                await wait()
                precondition(!panel.isVisible, "Clicking the menu bar icon again must close the panel")
                statusClick()
                await wait()
                check("reopened via menu bar")
                sendPanelHotKey()
                await wait()
                precondition(!panel.isVisible, "The shortcut must close a panel opened from the menu bar")
                sendPanelHotKey()
                await wait()
                check("reopened via shortcut")
                statusClick()
                await wait()
                precondition(!panel.isVisible, "The menu bar must close a panel opened by the shortcut")
                print(mode, "both entrances open and close the same panel")
                // Recreate transient loss of key status and a stale dismiss callback.
                model.show()
                loseFocus()
                await wait()
                check("transient key loss")
                loseFocus()
                model.show()
                await wait()
                check("stale dismiss")
                model.show()
                model.dismiss()
                await wait()
                precondition(!panel.isVisible, "Dismiss must cancel the delayed retry")
                model.show()
                model.openSettings()
                await wait()
                precondition(!panel.isVisible && model.settingsWindow?.isVisible == true)
                model.settingsWindow?.close()
                _ = model.applicationShouldHandleReopen(app, hasVisibleWindows: false)
                await wait()
                check("reopen after settings")
                precondition(model.demo && board.changeCount == initial && model.timer == nil)
                model.setCombination(RecordedKey.make(code: kVK_ANSI_K, flags:[.control,.option,.command,.shift]), for: .panel)
                precondition(model.shortcut && model.prefs.hotkey.1 == kVK_ANSI_K && model.demo)
                model.record()
                precondition(model.firstRecordingPrompt && model.demo && model.timer == nil)
                model.firstRecordingPrompt = false
                precondition(model.demo && board.changeCount == initial && model.timer == nil)
                model.record()
                try! model.startFirstRecording()
                precondition(!model.demo && model.recording && model.shortcut && model.history.clips.isEmpty && model.prefs.storage == .all)
                model.record()
                precondition(model.shortcut && model.timer == nil && board.changeCount == initial)
                model.dismiss()
                await wait()
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.createsNewApplicationInstance = false
                #if ISOLATED_TESTS
                configuration.activates = false
                #endif
                let reopened = try? await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
                precondition(reopened?.processIdentifier == ProcessInfo.processInfo.processIdentifier)
                await wait()
                check("Launch Services reopen")
                precondition(!model.recording, "Reopening the panel must preserve a manual pause")
                loseFocus()
                await wait()
                precondition(!panel.isVisible, "Ordinary focus loss should dismiss")
            }
            if mode == "restart" {
                app.hide(nil)
                await wait()
                precondition(app.isHidden || !panel.isVisible)
                statusClick()
                await wait()
                check("unhide via menu bar")
            }
            precondition(board.changeCount == initial)
            print(mode, "PASSED")
            board.releaseGlobally()
            if mode == "hidden" { defaults.removePersistentDomain(forName: domain) }
            defaults.synchronize()
            try? FileManager.default.removeItem(at: folder)
            app.terminate(nil)
        }
        withExtendedLifetime(model) { app.run() }
    }

    // Deliver a Carbon event to this process only. Never synthesize a system paste.
    static func sendPanelHotKey() {
        var event: EventRef?
        precondition(CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed),
                                 GetCurrentEventTime(), 0, &event) == noErr)
        defer { ReleaseEvent(event) }
        var id = EventHotKeyID(signature: 0x4D454D4F, id: 1)
        precondition(SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                       MemoryLayout<EventHotKeyID>.size, &id) == noErr)
        precondition(SendEventToEventTarget(event, GetApplicationEventTarget()) == noErr)
    }
}
