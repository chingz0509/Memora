import AppKit
import Carbon.HIToolbox
import IOKit.hidsystem

struct PasteFallback {
    let id: UUID
    let identity: Data
    let plainOnly: Bool
    let revision: Int
    let session: UUID?
}

struct PasteHandoff {
    enum Step { case wait, send, cancel }
    let target: pid_t
    let deadline: TimeInterval
    private var observed = false

    init(target: pid_t, now: TimeInterval) {
        self.target = target
        deadline = now + 0.6
    }

    // Activation can precede a ready editor. Require two consecutive foreground samples.
    mutating func step(front: pid_t?, owner: pid_t, now: TimeInterval) -> Step {
        guard now < deadline else { return .cancel }
        if front == target {
            if observed { return .send }
            observed = true
            return .wait
        }
        return !observed && (front == owner || front == nil) ? .wait : .cancel
    }
}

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
        let revision = pasteboard.changeCount
        let queueSession = sequenceID == nil ? nil : sequenceSession
        guard CGPreflightPostEventAccess() else {
            requestPastePermission(clip, plainOnly: plainOnly, revision: revision, session: queueSession)
            return false
        }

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
            let process = ProcessInfo.processInfo
            var handoff = PasteHandoff(target: target.processIdentifier, now: process.systemUptime)
            while let self, self.pendingPaste == attempt {
                guard self.presentationID == presentation, !target.isTerminated, !self.screenshot.active,
                      sequenceID == nil || (self.sequenceSession == queueSession && self.sequenceIDs.first == sequenceID) else {
                    self.pendingPaste = nil
                    return
                }
                switch handoff.step(front: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                                    owner: process.processIdentifier, now: process.systemUptime) {
                case .send:
                    self.pendingPaste = nil
                    guard let current = self.history.clips.first(where: { $0.id == clip.id }),
                          !current.expired, current.identity == clip.identity,
                          current.files.isEmpty || current.availableFiles == current.files else {
                        self.reportPasteFailure("记录已变化或原文件不可用，请重新选择")
                        return
                    }
                    guard self.pasteboard.changeCount == revision else {
                        self.reportPasteFailure("剪贴板已变化，已取消粘贴")
                        return
                    }
                    guard CGPreflightPostEventAccess() else {
                        self.requestPastePermission(clip, plainOnly: plainOnly, revision: revision, session: queueSession)
                        return
                    }
                    guard !clip.expired, !target.isTerminated, self.targetApp == target,
                          let keys = Self.pasteEvents(), self.pasteboard.changeCount == revision,
                          self.writeClipToClipboard(clip, plainOnly: plainOnly) else {
                        self.reportPasteFailure("无法粘贴这条记录")
                        return
                    }
                    keys.forEach { $0.postToPid(target.processIdentifier) }
                    self.recordUse(clip.id)
                    if sequenceID != nil { self.skipSequence() }
                    return
                case .cancel:
                    self.pendingPaste = nil
                    self.reportPasteFailure("未能返回目标应用，请重试")
                    return
                case .wait:
                    try? await Task.sleep(nanoseconds: 20_000_000)
                }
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

    func copyAfterPermissionPrompt(_ request: PasteFallback) {
        guard !interfaceLocked, !locked, !demo, pendingPaste == nil, !screenshot.active else { return }
        guard request.session == nil || (request.session == sequenceSession && sequenceIDs.first == request.id),
              let clip = history.clips.first(where: { $0.id == request.id }),
              !clip.expired, clip.identity == request.identity else {
            reportPasteFailure("记录或队列已变化，请重新选择")
            return
        }
        guard pasteboard.changeCount == request.revision else {
            reportPasteFailure("剪贴板已变化，已取消复制")
            return
        }
        choose(clip, copyOnly: true, plainOnly: request.plainOnly, sequenceID: request.session == nil ? nil : request.id,
               copyFeedback: "已复制，请在目标应用按 ⌘V")
    }

    private func requestPastePermission(_ clip: Clip, plainOnly: Bool, revision: Int, session: UUID?) {
        #if PREVIEW && !PASTE_FOCUS_TESTS
        reportPasteFailure("直接粘贴需要系统授权")
        #else
        let request = PasteFallback(id: clip.id, identity: clip.identity, plainOnly: plainOnly, revision: revision, session: session)
        let approved = AXIsProcessTrusted()
        let alert = NSAlert()
        alert.messageText = approved ? "请重新打开 Memora" : "允许 Memora 直接粘贴"
        alert.informativeText = (approved ? "重新打开后，辅助功能授权才会生效。" : "直接粘贴需要在系统设置的「辅助功能」中允许 Memora。")
            + "也可以先复制，回到目标应用按 ⌘V。"
        if !approved { alert.addButton(withTitle: "打开系统设置") }
        alert.addButton(withTitle: "这次仅复制")
        alert.addButton(withTitle: "取消").keyEquivalent = "\u{1b}"
        let finish: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            if response == (approved ? .alertFirstButtonReturn : .alertSecondButtonReturn) {
                // AppKit returns key status to the panel after the sheet completion.
                DispatchQueue.main.async { [weak self] in self?.copyAfterPermissionPrompt(request) }
                return
            }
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
