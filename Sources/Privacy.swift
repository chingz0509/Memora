import SwiftUI
import Carbon.HIToolbox
import LocalAuthentication

extension Clip {
    var containsSensitiveText: Bool {
        if let parts {
            return parts.contains { [$0.text, $0.url, $0.title].compactMap { $0 }.contains(where: SensitiveText.matches) }
        }
        return [editableText, linkLabel, title].compactMap { $0 }.contains(where: SensitiveText.matches)
    }
}

@MainActor extension Controller {
    func masksPreview(_ clip: Clip) -> Bool {
        !demo && prefs.hideSensitivePreviews != false && clip.hasSensitivePreview
    }

    func toggleSkip() {
        guard !demo, recording, !locked else {
            feedback.display("当前未记录", success: false)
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
        guard !demo, let expected else { return }
        _ = clearClipboardContents(ifUnchanged: expected)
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
        stopMonitoringPanelClicks()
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
