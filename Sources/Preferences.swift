import AppKit
import SwiftUI
import ServiceManagement
import Carbon.HIToolbox

enum StorageScope: String, CaseIterable, Identifiable {
    case session = "仅本次", favorites = "仅加密保存收藏", all = "加密保存全部"
    var id: String { rawValue }
    var hint: String {
        switch self {
        case .session: return "退出后清空所有内容，包括收藏和自定义分组。"
        case .favorites: return "仅加密保存加星的记录及分组名称和顺序。未加星的记录，包括分组中的内容，退出后清空。"
        case .all: return "加密保存本次已有和新复制的内容。收藏、置顶和分组记录不按天清理，手动设置的到期时间仍有效。"
        }
    }
}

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
    var favoritesOnly: Bool?
    var capacityMiB: Int?
    var appLock: Bool?
    var filterSensitive: Bool?
    var privacyKeys: Bool?
    var quickPaste: Bool?
    var autoClearSeconds: Int?
    var promoteUsed: Bool?
    var plainByDefault: Bool?
    var favoriteSort: String?
    var panelWidth: Int?
    var panelHeight: Int?
    var panelPosition: String?
    var customPanelKey: RecordedKey?
    var customCaptureKey: RecordedKey?
    var mergeOrder: String?
    var mergeSeparator: String?
    var storage: StorageScope {
        get { favoritesOnly == true ? .favorites : persist ? .all : .session }
        set {
            persist = newValue == .all
            favoritesOnly = newValue == .favorites
        }
    }
    var budget: Int {
        let mb = capacityMiB ?? 64
        return ([32,64,128,256].contains(mb) ? mb : 64) * 1024 * 1024
    }
    var emptyHistory: History { History(limit: limit, budget: budget) }
    static let captureKeys: [(String, Int, Int)] = [
        ("⌥⌘A", kVK_ANSI_A, optionKey | cmdKey),
        ("⇧⌘A", kVK_ANSI_A, shiftKey | cmdKey),
        ("⌃⌥A", kVK_ANSI_A, controlKey | optionKey),
        ("关闭", kVK_ANSI_A, 0)
    ]
    var captureKey: (String, Int, Int) {
        if let customCaptureKey { return customCaptureKey.tuple }
        let index = captureShortcut ?? 0
        return Self.captureKeys.indices.contains(index) ? Self.captureKeys[index] : Self.captureKeys[0]
    }
    static let keys: [(String, Int, Int)] = [
        ("⇧⌘V", kVK_ANSI_V, shiftKey | cmdKey),
        ("⌥⌘V", kVK_ANSI_V, optionKey | cmdKey),
        ("⌃⌥V", kVK_ANSI_V, controlKey | optionKey),
        ("⇧⌘C", kVK_ANSI_C, shiftKey | cmdKey)
    ]
    var hotkey: (String, Int, Int) { customPanelKey?.tuple ?? (Self.keys.indices.contains(shortcut) ? Self.keys[shortcut] : Self.keys[0]) }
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
        if !storageMessage.isEmpty { return "本机保存异常，请检查历史记录设置" }
        if prefs.storage == .favorites { return "仅加密保存收藏 · 其他记录退出即清空" }
        if prefs.persist && prefs.days == 0 { return "本机加密保存 · 不按天清理" }
        return prefs.persist ? "本机加密保存 " + String(prefs.days) + " 天 · 收藏、置顶与分组不按天清理" : "仅本次使用，退出即清空"
    }
    func loadState() {
        #if !PREVIEW
        restore(Preferences.read())
        // Opening the panel never requires clipboard access or recording consent.
        installKey()
        if !demo { restoreRecording() }
        #endif
    }
    func restore(_ saved: Preferences) {
        prefs = saved
        guard prefs.started else { return }
        demo = false
        interfaceLocked = prefs.appLock == true
        history = prefs.emptyHistory
        groups = []
        if prefs.storage != .session { loadArchive() }
    }
    func startFirstRecording(_ scope: StorageScope) throws {
        guard demo, !interfaceLocked else { return }
        let library: LibrarySnapshot
        let restored: History
        if scope == .session {
            library = LibrarySnapshot(clips: [], groups: [])
            restored = prefs.emptyHistory
        } else {
            library = try archive.loadLibrary()
            _ = try archive.key(true)
            restored = try restoredHistory(from: library, scope: scope)
        }
        var settings = prefs
        settings.storage = scope
        settings.started = true
        settings.pauseUntil = nil
        cancelResume()
        prefs = settings
        stopSequence()
        demo = false
        history = restored
        groups = library.groups
        endSelection()
        resetFilters()
        query = ""
        tab = .history
        if shortcut { installRecordingKeys() } else { installKey() }
        setRecording(true)
        recognizeNextImage()
        firstRecordingPrompt = false
        focus += 1
        note = "已开启记录 · " + retentionHint
    }

    private func restoredHistory(from library: LibrarySnapshot, scope: StorageScope) throws -> History {
        var restored = prefs.emptyHistory
        for clip in library.clips.reversed() where scope == .all || clip.star {
            let inserted = restored.insert(clip, promoteUsed: prefs.promoteUsed == true)
            if !inserted && clip.star { throw RecoveryError.full }
        }
        restored.prune(days: scope == .all ? prefs.days : 0, promoteUsed: prefs.promoteUsed == true)
        return restored
    }

    func loadArchive() {
        guard prefs.storage != .session, !demo, !recording, history.clips.isEmpty else { return }
        do {
            let library = try archive.loadLibrary()
            let restored = try restoredHistory(from: library, scope: prefs.storage)
            groups = library.groups
            history = restored
            locked = false
            storageMessage = ""
            if history.clips.count != library.clips.count { persistHistory() }
            recognizeNextImage()
        } catch {
            locked = true
            storageMessage = "存档未解锁，记录已暂停。原文件已保留，请检查钥匙串后重试。"
        }
    }
    func persistHistory() {
        guard !demo, prefs.storage != .session, !locked else { return }
        let snapshot = snapshot(for: prefs.storage)
        writer.submit(snapshot.clips, groups: snapshot.groups) { [weak self] ok in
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
        validateDraft()
        let count = history.clips.count
        let selection = panel?.isVisible == true ? selected?.id : nil
        if history.limit != prefs.limit || history.budget != prefs.budget { capacityWarning = "" }
        history.limit = prefs.limit
        history.budget = prefs.budget
        history.prune(days: prefs.storage == .all ? prefs.days : 0, promoteUsed: prefs.promoteUsed == true)
        if count != history.clips.count {
            if groupDrop?.expired == true { groupDrop = nil }
            if linkRequest?.expired == true { linkRequest = nil }
            if detailTarget?.expired == true { detailTarget = nil }
            if memoTarget?.expired == true { memoTarget = nil }
            if expiryTarget?.expired == true { expiryTarget = nil }
            if partialFiles?.original.expired == true { partialFiles = nil }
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
        setStorage(value ? .all : .session)
    }
    private func snapshot(for scope: StorageScope) -> LibrarySnapshot {
        switch scope {
        case .session: return LibrarySnapshot(clips: [], groups: [])
        case .favorites: return LibrarySnapshot(clips: history.clips.filter(\.star), groups: groups)
        case .all: return LibrarySnapshot(clips: history.clips, groups: groups)
        }
    }
    func setStorage(_ scope: StorageScope, reviewed: LibraryReview? = nil) {
        guard !interfaceLocked, scope != prefs.storage, !locked || scope == .session else { return }
        if let reviewed, !matchesReview(reviewed) { return }
        var updated = history
        if scope == .all && !demo {
            let now = Date()
            for i in updated.clips.indices where !updated.clips[i].protected && updated.clips[i].expiresAt == nil {
                updated.clips[i].unprotectedAt = now
            }
            updated.prune(days: 0, now: now, promoteUsed: prefs.promoteUsed == true)
        }
        if !demo {
            let next = scope == .all ? LibrarySnapshot(clips: updated.clips, groups: groups) : snapshot(for: scope)
            do { try writer.replace(with: next) }
            catch {
                storageMessage = "未能切换保存范围，仍使用原设置。请检查钥匙串或磁盘后重试。"
                return
            }
        }
        discardUndo()
        history = updated
        prefs.storage = scope
        saveFailed = false
        locked = false
        storageMessage = ""
        if scope == .all { pruneHistory() }
    }
    func clearClipboard(ifUnchanged expected: Int) {
        guard !demo, !interfaceLocked else { return }
        let message: String
        if pasteboard.changeCount != expected {
            message = "剪贴板已更新，已保留新内容"
        } else {
            cancelAutoClear()
            lastChange = pasteboard.clearContents()
            pendingPaste = nil
            stopSequence()
            message = "已清空系统剪贴板，历史记录已保留"
        }
        if settingsWindow?.isVisible == true { feedback.display(message) }
        else { note = message }
    }

    func clearHistory() {
        guard !interfaceLocked else { return }
        // Ignore copies made before Clear, even if the timer hasn't seen them yet.
        // Do not touch the system pasteboard in demo or while paused.
        let boundary = recording && !demo ? pasteboard.changeCount : nil
        if !demo && prefs.storage != .session {
            do { try writer.clear() }
            catch { storageMessage = "清空失败，请检查文件权限。"; return }
            saveFailed = false
            locked = false
            storageMessage = ""
        }
        discardUndo()
        stopSequence()
        memoTarget = nil
        expiryTarget = nil
        detailTarget = nil
        linkRequest = nil
        groupDrop = nil
        clearReview = nil
        recoverySummary = ""
        partialFiles = nil
        resetFilters()
        closePreview()
        endSelection()
        draft = nil
        if let boundary { lastChange = boundary }
        pendingPaste = nil
        capacityWarning = ""
        note = ""
        history = prefs.emptyHistory
        groups = []
        tab = .history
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
        if interfaceLocked {
            requestAccess { [weak self] in self?.openSettings() }
            return
        }
        cancelPanelPresentation()
        panel.orderOut(nil)
        endSelection()
        closePreview()
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 470),
                                  styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
            window.title = "Memora 设置"
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.contentView = NSHostingView(rootView: SettingsView(model: self))
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func windowDidMiniaturize(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === settingsWindow, prefs.appLock == true else { return }
        lockNow()
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === settingsWindow, panel?.isVisible != true {
            authContext?.invalidate()
            authContext = nil
            if prefs.appLock == true { interfaceLocked = true }
        }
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
    func pasteIfSafe(to target: NSRunningApplication?, change: Int, sequenceID: UUID? = nil) {
        guard let target, !target.isTerminated, AXIsProcessTrusted() else {
            feedback.display("已复制，无法直接粘贴。请按 ⌘V", success: false)
            return
        }
        let queueSession = sequenceSession
        pendingPaste = change
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, self.pendingPaste == change else { return }
            self.pendingPaste = nil
            if let sequenceID, self.sequenceSession != queueSession || self.sequenceIDs.first != sequenceID { return }
            guard self.pasteboard.changeCount == change else {
                self.feedback.display("剪贴板已变化，已取消粘贴", success: false)
                return
            }
            guard (!self.panel.isVisible || (self.keepOpen && !self.panel.isKeyWindow)), !target.isTerminated, !self.screenshot.active,
                  self.targetApp?.processIdentifier == target.processIdentifier,
                  AXIsProcessTrusted(),
                  let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
                  let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else {
                self.feedback.display(sequenceID == nil ? "已复制，未发送粘贴指令。请按 ⌘V" : "目标已变化，顺序暂停。本条尚未发送。", success: false)
                return
            }
            down.flags = .maskCommand
            up.flags = .maskCommand
            down.postToPid(target.processIdentifier)
            up.postToPid(target.processIdentifier)
            if sequenceID != nil { self.skipSequence() }
            self.feedback.display("已发送粘贴指令" + (self.sequenceIDs.isEmpty ? "" : " · 还剩 \(self.sequenceIDs.count) 条" + (self.sequenceShortcut ? " · ⌃⌥⌘V 继续" : " · 打开面板继续")))
        }
    }
}
