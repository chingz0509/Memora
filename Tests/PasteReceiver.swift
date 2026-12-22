import AppKit

// A disposable editor. Never use the general pasteboard or log text from the user.
final class TestEditor: NSTextView {
    var board: NSPasteboard!
    var result = "empty"
    override func paste(_ sender: Any?) {
        guard NSApp.isActive, window?.isKeyWindow == true, window?.firstResponder === self,
              string.isEmpty, board.string(forType: .string) == "Memora 测试 42" else {
            result = "unexpected"; return
        }
        result = readSelection(from: board) && string == "Memora 测试 42" ? "received" : "invalid"
    }
}

@main struct PasteReceiver {
    @MainActor static func main() {
        let args = CommandLine.arguments
        guard args.count == 4, ["A", "B"].contains(args[1]) else { return }
        let dir = URL(fileURLWithPath: args[2])
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let area = NSScreen.main!.visibleFrame
        let rect = NSRect(x: area.minX + 16, y: area.minY + (args[1] == "A" ? 16 : 116), width: 205, height: 52)
        let window = NSWindow(contentRect: rect, styleMask: [.titled], backing: .buffered, defer: false)
        window.title = "Memora · 测试 " + args[1]
        window.animationBehavior = .none
        let text = TestEditor(frame: NSRect(origin: .zero, size: rect.size))
        text.isRichText = false
        text.board = NSPasteboard(name: .init(args[3]))
        text.textContainerInset = NSSize(width: 6, height: 8)
        window.contentView = text
        let menu = NSMenu()
        menu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        app.mainMenu = menu
        window.orderBack(nil)
        window.makeFirstResponder(text)
        let start = Date()
        var last = ""
        Timer.scheduledTimer(withTimeInterval: 0.015, repeats: true) { _ in
            MainActor.assumeIsolated {
                if Date().timeIntervalSince(start) > 16 || FileManager.default.fileExists(atPath: dir.appendingPathComponent("stop").path) {
                    app.terminate(nil)
                    return
                }
                let key = app.isActive && window.isKeyWindow && window.firstResponder === text
                let state = (key ? "ready" : "inactive") + " " + text.result
                if state != last {
                    // The test opens the panel from a background task, without a user hotkey.
                    if #available(macOS 14.0, *), key,
                       let driver = NSRunningApplication.runningApplications(withBundleIdentifier: "local.memora.paste-test.MemoraPasteTest").first {
                        app.yieldActivation(to: driver)
                    }
                    try? state.write(to: dir.appendingPathComponent(args[1]), atomically: true, encoding: .utf8)
                    last = state
                }
            }
        }
        withExtendedLifetime(window) { app.run() }
    }
}
