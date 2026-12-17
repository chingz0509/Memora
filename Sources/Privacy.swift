import SwiftUI
import Carbon.HIToolbox
import LocalAuthentication

enum SensitiveText {
    // Conservative opt-in patterns. No matching content is retained in the UI or logs.
    private static let patterns = [
        #"^\s*[0-9]{4,8}\s*$"#,
        #"(?:验证码|动态码|校验码|一次性密码|verification\s*code|\botp\b|one.time\s*(?:code|password))[\s:：为是-]{0,12}[0-9]{4,8}\b"#,
        #"\b[0-9]{4,8}\s+(?:is (?:your|the)|为|是).{0,32}(?:code|验证码)"#,
        #"(?i)(?:password|passwd|密码|api[_-]?key|access[_-]?token|secret|token)["']?\s*[:=：]\s*\S+"#,
        #"-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY-----|\bBearer\s+\S{8,}|\b(?:gh[pousr]_|github_pat_|sk-)[A-Za-z0-9_-]{16,}"#
    ].compactMap { try? NSRegularExpression(pattern: $0, options: .caseInsensitive) }

    static func matches(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        return patterns.contains { $0.firstMatch(in: text, range: range) != nil }
    }
}

@MainActor extension Controller {
    static let pauseKey = (kVK_ANSI_P, controlKey | optionKey | cmdKey)
    static let skipKey = (kVK_ANSI_S, controlKey | optionKey | cmdKey)

    func installPrivacyKeys() {
        if let key = pauseKeyRef { UnregisterEventHotKey(key); pauseKeyRef = nil }
        if let key = skipKeyRef { UnregisterEventHotKey(key); skipKeyRef = nil }
        privacyKeyWarning = ""
        #if !PREVIEW
        guard !demo, installedHandler, prefs.privacyKeys == true else { return }
        func register(_ combo: (Int, Int), id: UInt32) -> EventHotKeyRef? {
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(combo.0), UInt32(combo.1),
                EventHotKeyID(signature: 0x4D454D4F, id: id), GetApplicationEventTarget(), 0, &ref)
            return status == noErr ? ref : nil
        }
        pauseKeyRef = register(Self.pauseKey, id: 4)
        skipKeyRef = register(Self.skipKey, id: 5)
        if pauseKeyRef == nil || skipKeyRef == nil {
            privacyKeyWarning = (pauseKeyRef == nil ? "暂停快捷键不可用。 " : "") +
                (skipKeyRef == nil ? "跳过快捷键不可用。" : "")
        }
        #endif
    }

    func quickPause() {
        guard !demo, !locked else { return }
        if !recording && interfaceLocked {
            requestAccess { [weak self] in self?.quickPause(); self?.lockIfHidden() }
            return
        }
        record()
    }

    func toggleSkip() {
        guard !demo, recording, !locked else {
            feedback.display("当前未记录", success: false)
            return
        }
        if skipNext && interfaceLocked {
            requestAccess { [weak self] in self?.skipNext = false; self?.lockIfHidden() }
            return
        }
        if !skipNext { poll() }
        skipNext.toggle()
        feedback.display(skipNext ? "将跳过下一次复制" : "已取消跳过")
    }

    func consumeSkip() -> Bool {
        guard skipNext else { return false }
        skipNext = false
        feedback.display("已跳过本次复制")
        return true
    }

    func cancelAutoClear() {
        clearTimer?.invalidate()
        clearTimer = nil
        clearRevision = nil
    }

    func scheduleAutoClear(_ revision: Int) {
        cancelAutoClear()
        guard !demo, let seconds = prefs.autoClearSeconds, [30,60,300].contains(seconds) else { return }
        clearRevision = revision
        let timer = Timer(timeInterval: TimeInterval(seconds), repeats: false) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, self.clearTimer === timer else { return }
                self.runAutoClear()
            }
        }
        clearTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func runAutoClear() {
        let expected = clearRevision
        cancelAutoClear()
        guard !demo, let expected, pasteboard.changeCount == expected else { return }
        lastChange = pasteboard.clearContents()
        pendingPaste = nil
    }

    func observePrivacy() {
        let center = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                      NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(self, selector: #selector(lockForSleep), name: event, object: nil)
        }
    }

    @objc func lockForSleep(_ notification: Notification) {
        lockNow()
    }

    func lockIfHidden() {
        if prefs.appLock == true, panel?.isVisible != true, settingsWindow?.isVisible != true {
            interfaceLocked = true
        }
    }

    func lockNow() {
        authContext?.invalidate()
        authContext = nil
        guard prefs.appLock == true else { return }
        cancelPanelPresentation()
        interfaceLocked = true
        pendingPaste = nil
        stopSequence()
        recordingKey = nil
        for window in [panel, settingsWindow].compactMap({ $0 }) {
            if let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .cancel) }
            window.orderOut(nil)
        }
        partialFiles = nil
        memoTarget = nil
        detailTarget = nil
        linkRequest = nil
        expiryTarget = nil
        datePickerOpen = false
        newGroupPrompt = false
        clear = false
        clearReview = nil
        groupDrop = nil
        discardPrompt = false
        undoProposal = nil
        endSelection()
        closePreview()
        settingsWindow?.contentView = nil
        settingsWindow = nil
    }

    func requestAccess(_ action: @escaping @MainActor () -> Void) {
        guard interfaceLocked else { action(); return }
        verifyOwner(reason: "解锁 Memora 历史和设置") { [weak self] in
            self?.interfaceLocked = false
            action()
        }
    }

    func setAppLock(_ enabled: Bool) {
        guard !demo, enabled != (prefs.appLock == true) else { return }
        verifyOwner(reason: enabled ? "开启 Memora 应用锁" : "关闭 Memora 应用锁") { [weak self] in
            self?.prefs.appLock = enabled
            self?.interfaceLocked = false
            self?.lockIfHidden()
        }
    }

    private func verifyOwner(reason: String, success: @escaping @MainActor () -> Void) {
        guard authContext == nil else { return }
        #if PREVIEW
        if simulatedAuthentication { success() }
        #else
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            feedback.display("系统身份验证不可用，请检查 Mac 登录密码设置", success: false)
            return
        }
        authContext = context
        Task { @MainActor [weak self] in
            let ok = (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
            guard let self, self.authContext === context else { return }
            self.authContext = nil
            if ok { success() }
            else { self.feedback.display("未通过验证，已取消操作", success: false) }
        }
        #endif
    }
}
