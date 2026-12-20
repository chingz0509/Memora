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

    func requestPasteAccess() {
        #if !PREVIEW
        prefs.pasteAccessRequested = true
        needsPasteAccess = !CGRequestPostEventAccess()
        #endif
    }

    private func handleMissingPasteAccess(forSequence: Bool) {
        needsPasteAccess = true
        if prefs.pasteAccessRequested != true { requestPasteAccess() }
        feedback.display(forSequence ? "已复制，请按 ⌘V，再跳过本条" : "已复制，请按 ⌘V")
    }

    func pasteIfSafe(to target: NSRunningApplication?, change: Int, sequenceID: UUID? = nil) {
        guard let target, !target.isTerminated else {
            feedback.display("已复制，请在目标应用按 ⌘V")
            return
        }
        guard CGPreflightPostEventAccess() else {
            handleMissingPasteAccess(forSequence: sequenceID != nil)
            return
        }
        needsPasteAccess = false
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
            guard CGPreflightPostEventAccess() else {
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
