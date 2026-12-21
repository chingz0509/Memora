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

    func paste(_ clip: Clip, plainOnly: Bool, to target: NSRunningApplication?, sequenceID: UUID?) -> Bool {
        guard pendingPaste == nil else { return false }
        guard let target, !target.isTerminated,
              ownsForeground || targetApp?.processIdentifier == target.processIdentifier else {
            reportPasteFailure("请从要粘贴的应用打开 Memora")
            return false
        }
        #if PREVIEW
        guard pasteTestTargets.contains(target) else { return false }
        #endif
        guard CGPreflightPostEventAccess() else {
            requestPastePermission()
            return false
        }

        let revision = pasteboard.changeCount
        let queueSession = sequenceSession
        if keepOpen {
            endSelection()
            cancelPanelPresentation()
            if panel.isKeyWindow {
                panel.orderOut(nil)
                panel.orderFrontRegardless()
            }
        } else {
            dismiss(restoringFocus: false)
        }
        restoreFocus(to: target)
        let presentation = presentationID
        let attempt = UUID()
        pendingPaste = attempt
        Task { @MainActor [weak self] in
            let deadline = ProcessInfo.processInfo.systemUptime + 0.6
            while let self, self.pendingPaste == attempt {
                guard self.presentationID == presentation, !target.isTerminated, !self.screenshot.active,
                      sequenceID == nil || (self.sequenceSession == queueSession && self.sequenceIDs.first == sequenceID) else {
                    self.pendingPaste = nil
                    return
                }
                if self.targetApp?.processIdentifier == target.processIdentifier {
                    self.pendingPaste = nil
                    guard self.pasteboard.changeCount == revision else {
                        self.reportPasteFailure("剪贴板已变化，已取消粘贴")
                        return
                    }
                    guard CGPreflightPostEventAccess() else { self.requestPastePermission(); return }
                    guard !clip.expired, let keys = Self.pasteEvents(),
                          self.writeClipToClipboard(clip, plainOnly: plainOnly) else {
                        self.reportPasteFailure("无法粘贴这条记录")
                        return
                    }
                    keys.forEach { $0.postToPid(target.processIdentifier) }
                    self.recordUse(clip.id)
                    if sequenceID != nil { self.skipSequence() }
                    return
                }
                guard self.ownsForeground, ProcessInfo.processInfo.systemUptime < deadline else {
                    self.pendingPaste = nil
                    self.reportPasteFailure("未能返回目标应用，请重试")
                    return
                }
                try? await Task.sleep(nanoseconds: 20_000_000)
            }
        }
        return true
    }

    private static func pasteEvents() -> [CGEvent]? {
        guard let source = CGEventSource(stateID: .combinedSessionState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) else {
            return nil
        }
        for key in [down, up] {
            key.flags = CGEventFlags(rawValue: CGEventFlags.maskCommand.rawValue | UInt64(NX_DEVICELCMDKEYMASK))
        }
        return [down, up]
    }

    func reportPasteFailure(_ message: String) {
        if panel?.isVisible == true { note = message }
        else { feedback.display(message, success: false) }
    }

    private func requestPastePermission() {
        #if PREVIEW
        reportPasteFailure("直接粘贴需要系统授权")
        #else
        let approved = AXIsProcessTrusted()
        let alert = NSAlert()
        alert.messageText = approved ? "请重新打开 Memora" : "允许 Memora 直接粘贴"
        alert.informativeText = approved ? "重开后，系统授权才会生效。" : "在系统设置中允许 Memora 粘贴到其他应用。"
        alert.addButton(withTitle: approved ? "好" : "打开系统设置")
        if !approved { alert.addButton(withTitle: "取消") }
        let finish: (NSApplication.ModalResponse) -> Void = { response in
            guard !approved, response == .alertFirstButtonReturn, !CGRequestPostEventAccess(),
                  let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
            NSWorkspace.shared.open(url)
        }
        if let panel, panel.isVisible {
            guard panel.attachedSheet == nil else { return }
            alert.beginSheetModal(for: panel, completionHandler: finish)
        } else {
            finish(alert.runModal())
        }
        #endif
    }
}
