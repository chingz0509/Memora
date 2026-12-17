import SwiftUI
import Carbon.HIToolbox

@MainActor extension Controller {
    static let nextKey = (kVK_ANSI_V, controlKey | optionKey | cmdKey)

    func startSequence() {
        guard !demo, !locked, selecting, markedIDs.count > 1 else { return }
        let ids = orderedIDs(in: visible)
        guard ids.count == markedIDs.count, Set(ids) == markedIDs else { return }
        stopSequence()
        sequenceIDs = ids
        sequenceTarget = destination
        endSelection()
        #if !PREVIEW
        if installedHandler {
            sequenceShortcut = RegisterEventHotKey(UInt32(Self.nextKey.0), UInt32(Self.nextKey.1),
                EventHotKeyID(signature: 0x4D454D4F, id: 3), GetApplicationEventTarget(), 0, &sequenceKey) == noErr
        }
        #endif
        advanceSequence()
    }

    func stopSequence() {
        if let key = sequenceKey { UnregisterEventHotKey(key) }
        sequenceKey = nil
        sequenceIDs = []
        sequenceShortcut = false
        sequenceTarget = nil
    }

    func skipSequence() {
        guard !sequenceIDs.isEmpty else { return }
        sequenceIDs.removeFirst()
        if sequenceIDs.isEmpty { stopSequence() }
    }

    func advanceSequence(manual: Bool = false) {
        if interfaceLocked, let id = sequenceIDs.first {
            requestAccess { [weak self] in
                guard let self else { return }
                defer { self.lockIfHidden() }
                if self.sequenceIDs.first == id { self.advanceSequence(manual: manual) }
            }
            return
        }
        guard !demo, !locked, let id = sequenceIDs.first else { return }
        if let reason = sequenceBlocker {
            sequenceFeedback(reason)
            return
        }
        guard let item = history.clips.first(where: { $0.id == id && !$0.expired }) else {
            sequenceFeedback("记录已移除，请打开面板跳过或结束")
            return
        }
        if !manual, let target = sequenceTarget,
           target.isTerminated || targetApp?.processIdentifier != target.processIdentifier {
            sequenceFeedback("目标应用已变化，请返回原应用或在面板中手动复制")
            return
        }
        let copyOnly = manual || sequenceTarget == nil || !prefs.paste
        if !copyOnly { destination = sequenceTarget }
        guard choose(item, copyOnly: copyOnly, sequenceID: id) else {
            sequenceFeedback("复制失败，请在面板中重新定位文件或跳过")
            return
        }
        // For direct paste, advance only when the guarded event is actually sent.
        guard pendingPaste == nil else { return }
        skipSequence()
        let remaining = sequenceIDs.count
        let hint = remaining == 0 ? "顺序完成" : "还剩 \(remaining) 条 · " + (sequenceShortcut ? "⌃⌥⌘V 下一条" : "打开面板继续")
        feedback.display("已复制，请按 ⌘V · " + hint)
    }

    private var sequenceBlocker: String? {
        if pendingPaste != nil { return "正在粘贴，请稍候" }
        if screenshot.active { return "请先完成或取消截图" }
        if panel?.attachedSheet != nil { return "请先处理面板中的对话框" }
        if draft != nil { return "顺序粘贴已暂停，请回到面板完成或取消编辑" }
        if selecting { return "顺序粘贴已暂停，请先退出多选" }
        return nil
    }

    private func sequenceFeedback(_ text: String) {
        if panel?.isVisible == true && panel?.attachedSheet == nil { note = text }
        else { feedback.display(text, success: false) }
    }
}

struct SequenceControls: View {
    @ObservedObject var model: Controller
    var body: some View {
        HStack(spacing: 12) {
            Text("顺序 · 剩余 \(model.sequenceIDs.count)").font(.callout)
            if model.sequenceShortcut { Text("⌃⌥⌘V").foregroundStyle(.secondary) }
            Button(model.prefs.paste && model.sequenceTarget != nil ? "粘贴下一条" : "复制下一条") { model.advanceSequence() }
                .disabled(model.pendingPaste != nil)
            Menu {
                Button("仅复制下一条") { model.advanceSequence(manual: true) }
                Button("跳过这一条", action: model.skipSequence)
                Button("结束顺序粘贴", action: model.stopSequence)
            } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            Button(action: model.stopSequence) { Image(systemName: "xmark") }.buttonStyle(.plain).help("结束顺序粘贴")
        }.padding(.horizontal, 12).padding(.vertical, 7).background(.thickMaterial, in: Capsule())
    }
}
