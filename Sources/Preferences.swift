import AppKit
import SwiftUI
import ServiceManagement
import Carbon.HIToolbox

struct Preferences: Codable {
    var started = false
    var persist = false
    var days = 7
    var limit = 100
    var resume = false
    var paste = false
    var shortcut = 0
    var excluded: [String: String] = [:]
    // An absent value in older archives selects the default shortcut.
    var captureShortcut: Int?
    var collectScreenshots: Bool?
    var screenshotDirectory: String?
    static let captureKeys: [(String, Int, Int)] = [
        ("⌥⌘A", kVK_ANSI_A, optionKey | cmdKey),
        ("⇧⌘A", kVK_ANSI_A, shiftKey | cmdKey),
        ("⌃⌥A", kVK_ANSI_A, controlKey | optionKey),
        ("关闭", kVK_ANSI_A, 0)
    ]
    var captureKey: (String, Int, Int) {
        let index = captureShortcut ?? 0
        return Self.captureKeys.indices.contains(index) ? Self.captureKeys[index] : Self.captureKeys[0]
    }
    static let keys: [(String, Int, Int)] = [
        ("⇧⌘V", kVK_ANSI_V, shiftKey | cmdKey),
        ("⌥⌘V", kVK_ANSI_V, optionKey | cmdKey),
        ("⌃⌥V", kVK_ANSI_V, controlKey | optionKey),
        ("⇧⌘C", kVK_ANSI_C, shiftKey | cmdKey)
    ]
    var hotkey: (String, Int, Int) { Self.keys.indices.contains(shortcut) ? Self.keys[shortcut] : Self.keys[0] }
    static let name = "Memora.preferences.v1"
    static func read() -> Preferences {
        guard let data = UserDefaults.standard.data(forKey: name),
              let prefs = try? JSONDecoder().decode(Preferences.self, from: data) else { return Preferences() }
        return prefs
    }
    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.name) }
    }
}

@MainActor extension Controller {
    var retentionHint: String {
        prefs.persist ? "本机加密保存 " + String(prefs.days) + " 天 · 收藏与工作不过期" : "仅本次使用，退出即清空"
    }
    func loadState() {
        #if !PREVIEW
        restore(Preferences.read())
        if !demo {
            installKey()
            if prefs.resume && !locked { record() }
        }
        #endif
    }
    func restore(_ saved: Preferences) {
        prefs = saved
        guard prefs.started else { return }
        demo = false
        history = History(limit: prefs.limit)
        if prefs.persist {
            do {
                let clips = try archive.load()
                for clip in clips.reversed() { history.insert(clip) }
                history.prune(days: prefs.days)
                if history.clips.count != clips.count { persistHistory() }
                recognizeNextImage()
            } catch {
                locked = true
                storageMessage = "未能解锁历史，原文件已保留。请检查钥匙串后重启。"
            }
        }
    }
    func persistHistory() {
        guard !demo, prefs.persist, !locked else { return }
        writer.submit(history.clips) { [weak self] ok in
            self?.storageMessage = ok ? "" : "加密保存失败，部分更改未写入。请检查钥匙串和磁盘。"
        }
    }
    func pruneHistory() {
        guard !demo else { return }
        let count = history.clips.count
        history.limit = prefs.limit
        history.prune(days: prefs.persist ? prefs.days : 0)
        if count != history.clips.count {
            closePreview()
            index = min(index, max(0, visible.count - 1))
            persistHistory()
        }
    }
    func setPersistence(_ value: Bool) {
        guard prefs.persist != value else { return }
        if !value {
            do { try writer.clear() }
            catch { storageMessage = "无法移除本地记录，请检查文件权限后重试。"; return }
            locked = false
            storageMessage = ""
        }
        prefs.persist = value
        if value { pruneHistory(); persistHistory() }
    }
    func clearHistory() {
        if !demo && prefs.persist {
            do { try writer.clear() }
            catch { storageMessage = "清空失败，请检查文件权限。"; return }
            locked = false
            storageMessage = ""
        }
        closePreview()
        history = History(limit: prefs.limit)
        index = 0
        query = ""
        // Drop pending file callbacks along with the cleared history.
        if systemShots != nil { refreshSystemShots(restart: true) }
    }
    func showUpdates() {
        settingsPage = 3
        openSettings()
    }
    func openSettings() {
        dismiss()
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 470),
                                  styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            window.title = "Memora 设置"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(model: self))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func pickExcluded() {
        let picker = NSOpenPanel()
        picker.directoryURL = URL(fileURLWithPath: "/Applications")
        picker.allowedContentTypes = [.application]
        picker.allowsMultipleSelection = true
        guard picker.runModal() == .OK else { return }
        for url in picker.urls {
            if let id = Bundle(url: url)?.bundleIdentifier {
                prefs.excluded[id] = url.deletingPathExtension().lastPathComponent
            }
        }
    }

    var targetApp: NSRunningApplication? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        return app
    }
    func pasteIfSafe(to target: NSRunningApplication?, change: Int) {
        guard let target, !target.isTerminated, AXIsProcessTrusted() else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, !self.panel.isVisible, !target.isTerminated,
                  self.targetApp?.processIdentifier == target.processIdentifier,
                  self.pasteboard.changeCount == change, AXIsProcessTrusted(),
                  let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
                  let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else { return }
            down.flags = .maskCommand
            up.flags = .maskCommand
            down.postToPid(target.processIdentifier)
            up.postToPid(target.processIdentifier)
        }
    }
}
