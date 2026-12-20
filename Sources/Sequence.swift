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
           target.isTerminated || (targetApp?.processIdentifier != target.processIdentifier
               && !(ownsForeground && panel.isKeyWindow && destination?.processIdentifier == target.processIdentifier)) {
            sequenceFeedback("目标应用已变化，请返回原应用或在面板中手动复制")
            return
        }
        if !copyOnly { destination = sequenceTarget }
        guard choose(item, copyOnly: copyOnly, sequenceID: id) else {
            sequenceFeedback("复制失败，请在面板中重新定位文件或跳过")
            return
        }
        guard copyOnly else { return }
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
    private let itemWidth: CGFloat = 224
    private let itemSpacing: CGFloat = 6
    @GestureState private var dragged: UUID?
    @GestureState private var displacement: CGFloat = 0

    private var paused: Bool { model.selecting || model.pendingPaste != nil }
    private var direct: Bool { model.sequenceUsesDirectPaste }
    private var actionTitle: String { model.demo ? "试用下一条" : direct ? "粘贴下一条" : "复制下一条" }

    var body: some View {
        HStack(spacing: 8) {
            if model.sequenceIDs.isEmpty {
                Text(model.visible.isEmpty ? "复制内容后，点卡片加入" : "点卡片加入队列")
                    .foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
            } else {
                queue
                Text("\(model.sequenceIDs.count) 条")
                    .foregroundStyle(.secondary).monospacedDigit().fixedSize()
                    .accessibilityLabel("剩余 \(model.sequenceIDs.count) 条")
                Button(action: model.skipSequence) {
                    Image(systemName: "forward.end").frame(minWidth: 24, minHeight: 24)
                }
                .buttonStyle(.borderless).disabled(paused)
                .accessibilityLabel("跳过").help("跳过下一条")
                Button(actionTitle) { model.advanceSequence() }
                    .buttonStyle(.borderedProminent).disabled(paused).fixedSize()
                    .help(direct ? (model.sequenceShortcut ? "⌃⌥⌘V 粘贴下一条" : actionTitle) : "复制后，用 ⌘V 粘贴")
                    .contextMenu {
                        if direct {
                            Button("仅复制") { model.advanceSequence(manual: true) }.disabled(paused)
                        }
                    }
            }
            Button(action: model.stopSequence) {
                Image(systemName: "xmark").frame(minWidth: 24, minHeight: 24)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("结束顺序粘贴").help("结束顺序粘贴")
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .frame(height: 42)
        .background(.primary.opacity(0.035))
        .overlay(alignment: .top) { Divider().opacity(0.55) }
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
            .frame(height: 34)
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
            Text(String(index + 1)).monospacedDigit().foregroundStyle(.secondary)
            Text(title).fontWeight(index == 0 ? .semibold : .regular)
                .lineLimit(index == 0 ? 2 : 1).frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 8).frame(width: itemWidth, height: 34)
        .background(moving || index == 0 ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.055),
                    in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .highPriorityGesture(reorderGesture(id), including: model.canEditSequenceOrder ? .gesture : .none)
        .offset(x: moving ? displacement : 0)
        .zIndex(moving ? 1 : 0)
        .help(title + " · 拖动调整顺序")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(index == 0 ? "下一条，" + title : "\(index + 1)，" + title)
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
