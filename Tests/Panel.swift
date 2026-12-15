import AppKit

// Run in a separate test process with the real AppKit event loop. Remain
// in demo mode throughout, without registering a hotkey or polling the clipboard.
@main struct PanelTest {
    @MainActor static func main() {
        let app = NSApplication.shared
        let model = Controller()
        app.setActivationPolicy(.accessory)
        app.delegate = model
        Task { @MainActor in
            func settle() async {
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
            await settle()
            let panel = model.panel!
            let button = model.status.button!
            @MainActor func checkPanel(_ phase: String) {
                let visible = panel.isVisible && panel.occlusionState.contains(.visible)
                print(phase, "visible:", visible, "key:", panel.isKeyWindow, "frame:", panel.frame)
                guard visible, panel.isKeyWindow, model.demo, !model.recording else { exit(1) }
            }
            checkPanel("Launch")
            for i in 1...3 {
                model.dismiss()
                await settle()
                precondition(!panel.isVisible)
                precondition(button.sendAction(button.action!, to: button.target))
                await settle()
                checkPanel("Status action \(i)")
                precondition(panel.frame.maxY == panel.screen!.visibleFrame.maxY - 8)
            }
            model.dismiss()
            await settle()
            _ = model.applicationShouldHandleReopen(app, hasVisibleWindows: false)
            await settle()
            checkPanel("Reopen")
            precondition(panel.frame.minY == panel.screen!.visibleFrame.minY + 16)
            model.toggle()
            await settle()
            precondition(!panel.isVisible)
            model.toggle()
            await settle()
            checkPanel("Shortcut callback")
            model.openSettings()
            await settle()
            precondition(!panel.isVisible && model.settingsWindow?.isVisible == true)
            precondition(!model.prefs.persist && !model.prefs.resume && !model.prefs.paste)
            model.settingsWindow?.close()
            print("Settings window and privacy defaults passed")
            app.terminate(nil)
        }
        withExtendedLifetime(model) { app.run() }
    }
}
