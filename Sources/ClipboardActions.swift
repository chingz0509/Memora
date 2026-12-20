import AppKit
import Carbon.HIToolbox
import IOKit.hidsystem

@MainActor extension Controller {
    func writeClipToClipboard(_ clip: Clip, plainOnly: Bool) -> Bool {
        guard Clipboard.write(clip, to: pasteboard, plainOnly: plainOnly) else { return false }
        pendingPaste = nil
        lastChange = pasteboard.changeCount
        scheduleAutoClear(lastChange)
        return true
    }

    func clearClipboardContents(ifUnchanged expected: Int) -> Bool {
        guard pasteboard.changeCount == expected else { return false }
        cancelAutoClear()
        lastChange = pasteboard.clearContents()
        pendingPaste = nil
        return true
    }

    @discardableResult
    func refreshPasteAccess() -> Bool {
        let allowed = CGPreflightPostEventAccess()
        updatePasteAccess(allowed)
        return allowed
    }

    func updatePasteAccess(_ allowed: Bool) {
        if hasPasteAccess != allowed { hasPasteAccess = allowed }
        guard allowed, needsPasteAccess || prefs.pasteAccessConfirmationPending == true else { return }
        needsPasteAccess = false
        prefs.pasteAccessConfirmationPending = nil
        feedback.display("已授权，可以直接粘贴")
    }

    func requestPasteAccess() {
        #if !PREVIEW
        if refreshPasteAccess() { return }
        let previouslyRequested = prefs.pasteAccessRequested == true
        prefs.pasteAccessRequested = true
        prefs.pasteAccessConfirmationPending = true
        needsPasteAccess = true
        updatePasteAccess(CGRequestPostEventAccess())
        if !hasPasteAccess, previouslyRequested,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }

    private func handleMissingPasteAccess(forSequence: Bool) {
        needsPasteAccess = true
        if prefs.pasteAccessConfirmationPending != true { prefs.pasteAccessConfirmationPending = true }
        feedback.display(forSequence ? "已复制，请按 ⌘V，再跳过本条" : "直贴未获系统授权，已复制。按 ⌘V 粘贴")
        if prefs.pasteAccessRequested != true { requestPasteAccess() }
    }

    func pasteIfSafe(to target: NSRunningApplication?, change: Int, sequenceID: UUID? = nil) {
        guard let target, !target.isTerminated else {
            feedback.display("已复制，请在目标应用按 ⌘V")
            return
        }
        guard refreshPasteAccess() else {
            handleMissingPasteAccess(forSequence: sequenceID != nil)
            return
        }
        let queueSession = sequenceSession
        let presentation = presentationID
        pendingPaste = change
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, self.pendingPaste == change else { return }
            self.pendingPaste = nil
            if let sequenceID, self.sequenceSession != queueSession || self.sequenceIDs.first != sequenceID { return }
            guard self.pasteboard.changeCount == change else {
                self.feedback.display("剪贴板已变化，已取消粘贴", success: false)
                return
            }
            guard self.refreshPasteAccess() else {
                self.handleMissingPasteAccess(forSequence: sequenceID != nil)
                return
            }
            guard self.presentationID == presentation,
                  (!self.panel.isVisible || (self.keepOpen && !self.panel.isKeyWindow)),
                  !target.isTerminated, !self.screenshot.active,
                  self.targetApp?.processIdentifier == target.processIdentifier,
                  let source = CGEventSource(stateID: .combinedSessionState),
                  let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else {
                self.feedback.display(sequenceID == nil ? "已复制，未发送粘贴指令。请按 ⌘V" : "目标已变化，顺序暂停。本条尚未发送。", success: false)
                return
            }
            let command = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | UInt64(NX_DEVICELCMDKEYMASK))
            down.flags = command
            up.flags = command
            down.post(tap: .cgSessionEventTap)
            up.post(tap: .cgSessionEventTap)
            if sequenceID != nil { self.skipSequence() }
            self.feedback.display("已发送粘贴指令" + (self.sequenceIDs.isEmpty ? "" : " · 还剩 \(self.sequenceIDs.count) 条" + (self.sequenceShortcut ? " · ⌃⌥⌘V 继续" : " · 打开面板继续")))
        }
    }
}
