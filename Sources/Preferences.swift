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
    var silentLaunch: Bool?
    var pauseUntil: Date?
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
        if locked { return "存档未解锁，记录已暂停" }
        if prefs.persist && !storageMessage.isEmpty { return "本机保存异常，请检查历史记录设置" }
        return prefs.persist ? "本机加密保存 " + String(prefs.days) + " 天 · 收藏与工作不过期" : "仅本次使用，退出即清空"
    }
    func loadState() {
        #if !PREVIEW
        restore(Preferences.read())
        if !demo {
            installKey()
            restoreRecording()
        }
        #endif
    }
    func restore(_ saved: Preferences) {
        prefs = saved
        guard prefs.started else { return }
        demo = false
        history = History(limit: prefs.limit)
        if prefs.persist { loadArchive() }
    }
    func loadArchive() {
        guard prefs.persist, !demo, !recording, history.clips.isEmpty else { return }
        do {
            let clips = try archive.load()
            var restored = History(limit: prefs.limit)
            for clip in clips.reversed() { restored.insert(clip) }
            restored.prune(days: prefs.days)
            history = restored
            locked = false
            storageMessage = ""
            if history.clips.count != clips.count { persistHistory() }
            recognizeNextImage()
        } catch {
            locked = true
            storageMessage = "存档未解锁，记录已暂停。原文件已保留，请检查钥匙串后重试。"
        }
    }
    func persistHistory() {
        guard !demo, prefs.persist, !locked else { return }
        writer.submit(history.clips) { [weak self] ok in
            guard let self else { return }
            if !ok && !self.saveFailed {
                self.feedback.display("加密保存失败，请检查历史记录设置", success: false)
            }
            self.saveFailed = !ok
            self.storageMessage = ok ? "" : "加密保存失败，部分更改未写入。请检查钥匙串和磁盘。"
        }
    }
    func pruneHistory() {
        guard !demo else { return }
        let count = history.clips.count
        let selection = panel?.isVisible == true ? selected?.id : nil
        if history.limit != prefs.limit { capacityWarning = "" }
        history.limit = prefs.limit
        history.prune(days: prefs.persist ? prefs.days : 0)
        if count != history.clips.count {
            reconcileSelection()
            if let selection, let position = visible.firstIndex(where: { $0.id == selection }) {
                index = position
            } else {
                closePreview()
                index = min(index, max(0, visible.count - 1))
            }
            persistHistory()
        }
    }
    func setPersistence(_ value: Bool) {
        guard prefs.persist != value else { return }
        if !value {
            do { try writer.clear() }
            catch { storageMessage = "无法移除本地记录，请检查文件权限后重试。"; return }
            saveFailed = false
            locked = false
            storageMessage = ""
        }
        prefs.persist = value
        if value { pruneHistory(); persistHistory() }
    }
    func clearHistory() {
        // Ignore copies made before Clear, even if the timer hasn't seen them yet.
        // Do not touch the system pasteboard in demo or while paused.
        let boundary = recording && !demo ? pasteboard.changeCount : nil
        if !demo && prefs.persist {
            do { try writer.clear() }
            catch { storageMessage = "清空失败，请检查文件权限。"; return }
            saveFailed = false
            locked = false
            storageMessage = ""
        }
        closePreview()
        endSelection()
        draft = nil
        kind = nil
        if let boundary { lastChange = boundary }
        pendingPaste = nil
        capacityWarning = ""
        note = ""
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
    func showHistorySettings() {
        settingsPage = 1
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
        guard let target, !target.isTerminated, AXIsProcessTrusted() else {
            feedback.display("已复制，无法直接粘贴。请按 ⌘V", success: false)
            return
        }
        pendingPaste = change
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, self.pendingPaste == change else { return }
            self.pendingPaste = nil
            guard self.pasteboard.changeCount == change else {
                self.feedback.display("剪贴板已变化，已取消粘贴", success: false)
                return
            }
            guard !self.panel.isVisible, !target.isTerminated, !self.screenshot.active,
                  self.targetApp?.processIdentifier == target.processIdentifier,
                  AXIsProcessTrusted(),
                  let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
                  let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else {
                self.feedback.display("已复制，未发送粘贴指令。请按 ⌘V", success: false)
                return
            }
            down.flags = .maskCommand
            up.flags = .maskCommand
            down.postToPid(target.processIdentifier)
            up.postToPid(target.processIdentifier)
            self.feedback.display("已发送粘贴指令")
        }
    }
}
