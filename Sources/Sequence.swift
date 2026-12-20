import SwiftUI
import Carbon.HIToolbox

@MainActor extension Controller {
    static let nextKey = (kVK_ANSI_V, controlKey | optionKey | cmdKey)

    func openSequence() {
        guard !locked, !interfaceLocked, sequenceSession == nil else { return }
        sequenceSession = UUID()
        sequenceTarget = destination
    }

    func toggleSequenceItem(_ clip: Clip) {
        guard canEditSequenceOrder, !clip.expired else { return }
        if let index = sequenceIDs.firstIndex(of: clip.id) {
            sequenceIDs.remove(at: index)
            if sequenceIDs.isEmpty { releaseSequenceShortcut() }
        } else {
            appendToSequence([clip.id])
        }
    }

    func enqueueSelection() {
        guard selecting, !markedIDs.isEmpty, pendingPaste == nil else { return }
        let ids = orderedIDs(in: visible)
        guard ids.count == markedIDs.count, Set(ids) == markedIDs else { return }
        appendToSequence(ids)
        if ids.allSatisfy(sequenceIDs.contains) { endSelection() }
    }

    func appendToSequence(_ ids: [UUID]) {
        guard !locked, !interfaceLocked, pendingPaste == nil else { return }
        let available = Set(history.clips.lazy.filter { !$0.expired }.map(\.id))
        var seen = Set(sequenceIDs)
        let added = ids.filter { available.contains($0) && seen.insert($0).inserted }
        guard !added.isEmpty else { return }
        openSequence()
        let wasEmpty = sequenceIDs.isEmpty
        sequenceIDs.append(contentsOf: added)
        guard wasEmpty else { return }
        #if !PREVIEW
        if !demo, installedHandler {
            sequenceShortcut = RegisterEventHotKey(UInt32(Self.nextKey.0), UInt32(Self.nextKey.1),
                EventHotKeyID(signature: 0x4D454D4F, id: 3), GetApplicationEventTarget(), 0, &sequenceKey) == noErr
        }
        #endif
    }

    func moveSequenceItem(_ id: UUID, to target: UUID) {
        guard canEditSequenceOrder, id != target,
              let from = sequenceIDs.firstIndex(of: id), let to = sequenceIDs.firstIndex(of: target) else { return }
        var order = sequenceIDs
        order.remove(at: from)
        order.insert(id, at: to)
        sequenceIDs = order
    }

    func moveSequenceItem(_ id: UUID, offset: Int) {
        guard let index = sequenceIDs.firstIndex(of: id) else { return }
        let destination = min(max(index + offset, 0), sequenceIDs.count - 1)
        moveSequenceItem(id, to: sequenceIDs[destination])
    }

    var canEditSequenceOrder: Bool {
        sequenceSession != nil && pendingPaste == nil && !interfaceLocked && !locked && !selecting && draft == nil
    }

    func stopSequence() {
        if sequenceSession != nil, partialFiles?.queueSession == sequenceSession { partialFiles = nil }
        releaseSequenceShortcut()
        sequenceIDs = []
        sequenceSession = nil
        sequenceTarget = nil
    }

    private func releaseSequenceShortcut() {
        if let key = sequenceKey { UnregisterEventHotKey(key) }
        sequenceKey = nil
        sequenceShortcut = false
    }

    func skipSequence() {
        guard pendingPaste == nil, !sequenceIDs.isEmpty else { return }
        sequenceIDs.removeFirst()
        if sequenceIDs.isEmpty { stopSequence() }
    }

    func advanceSequence(manual: Bool = false) {
        if interfaceLocked, let session = sequenceSession, let id = sequenceIDs.first {
            requestAccess { [weak self] in
                guard let self else { return }
                defer { self.lockIfHidden() }
                if self.sequenceSession == session, self.sequenceIDs.first == id { self.advanceSequence(manual: manual) }
            }
            return
        }
        guard !locked, let id = sequenceIDs.first else { return }
        if let reason = sequenceBlocker {
            sequenceFeedback(reason)
            return
        }
        guard let item = history.clips.first(where: { $0.id == id && !$0.expired }) else {
            sequenceFeedback("记录已移除，请打开面板跳过或结束")
            return
        }
        if demo {
            skipSequence()
            note = sequenceIDs.isEmpty ? "示例已完成。开启记录后，就能用自己的内容。" : "已试用「" + item.sequenceTitle + "」。"
            return
        }
        let copyOnly = manual || !sequenceUsesDirectPaste
        if !copyOnly, let target = sequenceTarget,
           target.isTerminated || targetApp?.processIdentifier != target.processIdentifier {
            sequenceFeedback("目标应用已变化，请返回原应用或在面板中手动复制")
            return
        }
        if !copyOnly { destination = sequenceTarget }
        guard choose(item, copyOnly: copyOnly, sequenceID: id) else {
            sequenceFeedback("复制失败，请在面板中重新定位文件或跳过")
            return
        }
        // For direct paste, advance only when the guarded event is actually sent.
        guard pendingPaste == nil else { return }
        skipSequence()
        let remaining = sequenceIDs.count
        let hint = remaining == 0 ? "已复制最后一条" : "已复制，还有 \(remaining) 条"
        feedback.display(hint + " · 按 ⌘V 粘贴" + (remaining > 0 && sequenceShortcut ? " · ⌃⌥⌘V 取下一条" : ""))
    }

    var sequenceUsesDirectPaste: Bool {
        !demo && prefs.paste && sequenceTarget != nil && !needsPasteAccess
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
    private let itemWidth: CGFloat = 150
    private let itemSpacing: CGFloat = 6
    @GestureState private var dragged: UUID?
    @GestureState private var displacement: CGFloat = 0

    private var paused: Bool { model.selecting || model.pendingPaste != nil }
    private var empty: Bool { model.sequenceIDs.isEmpty }
    private var direct: Bool { model.sequenceUsesDirectPaste }
    private var actionTitle: String { model.demo ? "试用下一条" : direct ? "粘贴下一条" : "复制下一条" }

    private var instruction: String {
        if empty {
            if model.visible.isEmpty && model.recording && !model.hasFilters && model.query.isEmpty {
                return "去其他应用复制内容，再回来点击卡片加入队列。"
            }
            return model.demo ? "点两张示例卡片，再试用下一条。" : "点下面的卡片添加。再点一次可移出。"
        }
        return model.demo ? "示例不会改动剪贴板。" : "复制后，回到刚才的应用按 ⌘V。"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text("顺序粘贴").fontWeight(.semibold).fixedSize()
                Spacer(minLength: 0)
                if direct && !empty {
                    Button("仅复制") { model.advanceSequence(manual: true) }.disabled(paused).fixedSize()
                }
                if !empty {
                    Button("跳过", action: model.skipSequence).disabled(paused).fixedSize()
                    Button(actionTitle) { model.advanceSequence() }
                        .buttonStyle(.borderedProminent).disabled(paused).fixedSize()
                        .help(!direct ? instruction : model.sequenceShortcut ? "⌃⌥⌘V 取下一条" : actionTitle)
                }
                Button("关闭队列", action: model.stopSequence).fixedSize()
                    .help("关闭队列，保留历史记录")
            }
            if let next = model.sequenceIDs.first {
                nextSummary(preview(model.history.clips.first { $0.id == next }))
                queue
            } else {
                Text(instruction).foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .frame(minHeight: 94)
        .background(.primary.opacity(0.045))
    }

    private func nextSummary(_ content: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("下一条").foregroundStyle(.secondary).fixedSize()
            Text(content).fontWeight(.medium).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(content)
            Text("剩余 \(model.sequenceIDs.count) 条")
                .foregroundStyle(.secondary).monospacedDigit().fixedSize()
        }
    }

    private var queue: some View {
        let clips = Dictionary(uniqueKeysWithValues: model.history.clips.map { ($0.id, $0) })
        return ScrollViewReader { reader in
            ScrollView(.horizontal) {
                LazyHStack(spacing: itemSpacing) {
                    ForEach(Array(model.sequenceIDs.enumerated()), id: \.element) { index, id in
                        queueItem(id, at: index, clip: clips[id]).id(id)
                    }
                }.padding(.horizontal, 1)
            }
            .frame(height: 31)
            .scrollIndicators(.hidden)
            .onChange(of: model.sequenceIDs.first) { id in
                if let id { reader.scrollTo(id, anchor: .leading) }
            }
        }
    }

    private func queueItem(_ id: UUID, at index: Int, clip: Clip?) -> some View {
        let title = preview(clip)
        let moving = dragged == id
        return HStack(spacing: 5) {
            Text(String(index + 1)).monospacedDigit()
                .foregroundStyle(index == 0 ? Color.accentColor : .secondary)
            Image(systemName: clip?.kind.icon ?? "exclamationmark.triangle")
            Text(title).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 8).frame(width: itemWidth, height: 28)
        .background(moving ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.primary.opacity(0.06)),
                    in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
        .highPriorityGesture(reorderGesture(id), including: model.canEditSequenceOrder ? .gesture : .none)
        .offset(x: moving ? displacement : 0)
        .zIndex(moving ? 1 : 0)
        .help(title + " · 拖动调整顺序")
        .accessibilityElement(children: .combine)
        .contextMenu {
            if index > 0 {
                    Button("前移") { model.moveSequenceItem(id, offset: -1) }
                    .disabled(!model.canEditSequenceOrder)
            }
            if index + 1 < model.sequenceIDs.count {
                    Button("后移") { model.moveSequenceItem(id, offset: 1) }
                    .disabled(!model.canEditSequenceOrder)
            }
        }
    }

    private func reorderGesture(_ id: UUID) -> some Gesture {
        let session = model.sequenceSession
        return DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .updating($dragged) { _, state, _ in state = id }
            .updating($displacement) { value, state, _ in state = value.translation.width }
            .onEnded { value in
                guard session == model.sequenceSession, abs(value.translation.height) < 44 else { return }
                let positions = Int((value.translation.width / (itemWidth + itemSpacing)).rounded())
                model.moveSequenceItem(id, offset: positions)
            }
    }

    private func preview(_ clip: Clip?) -> String {
        guard let clip, !clip.expired else { return "记录已移除" }
        return clip.sequenceTitle
    }
}

private extension Clip {
    var sequenceTitle: String {
        let preview = title ?? (kind == .picture ? recognizedText ?? content : content)
        let line = preview.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return line.isEmpty ? kind.rawValue : String(line.prefix(80))
    }
}
