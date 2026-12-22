import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers

struct DeletionRequest: Identifiable {
    enum Action { case single, selection, unstar, unstarSingle }
    let id = UUID()
    let action: Action
    let times: [UUID: Date]
    let protectedIDs: Set<UUID>
    var count: Int { times.count }
    var protectedCount: Int { protectedIDs.count }

    init(action: Action, clips: [Clip]) {
        self.action = action
        times = Dictionary(uniqueKeysWithValues: clips.map { ($0.id, $0.time) })
        protectedIDs = Set(clips.filter(\.protected).map(\.id))
    }

    func matches(_ clip: Clip) -> Bool {
        times[clip.id] == clip.time && protectedIDs.contains(clip.id) == clip.protected && !clip.expired
    }
}

extension Clip {
    var editableText: String? {
        switch kind {
        case .text, .link, .color: return content
        case .picture: return recognizedText
        case .files: return nil
        }
    }

    var pngData: Data? {
        guard kind == .picture, let image else { return nil }
        if image.starts(with: [137,80,78,71,13,10,26,10]) { return image }
        return NSBitmapImageRep(data: image)?.representation(using: .png, properties: [:])
    }
}

@MainActor extension Controller {
    // NSTextView's clipboard actions use the system board even if the controller has a private board.
    func blocksDemoShortcut(_ code: UInt16, modifiers: NSEvent.ModifierFlags) -> Bool {
        demo && modifiers.contains(.command) && [kVK_ANSI_X, kVK_ANSI_C, kVK_ANSI_V].contains(Int(code))
    }

    func clearQuery() {
        query = ""
        navigating = false
        focus += 1
    }

    // A filter may depend on the star, group, or path of the record just changed.
    func refreshResults(keeping previous: UUID?) {
        let items = visible
        reconcileSelection()
        if let previous, let i = items.firstIndex(where: { $0.id == previous }) {
            index = i
        } else {
            closePreview()
            index = min(index, max(0, items.count - 1))
        }
    }

    func resetResults() {
        endSelection()
        index = 0
        note = ""
        navigating = true
    }

    func endSelection() {
        anchorID = nil
        if !selectionOrder.isEmpty { selectionOrder = [] }
        if selecting { selecting = false }
        if !markedIDs.isEmpty { markedIDs = [] }
        if deletion != nil { deletion = nil }
    }

    func reconcileSelection() {
        guard selecting else { return }
        let ids = Set(visible.map(\.id))
        markedIDs.formIntersection(ids)
        selectionOrder.removeAll { !markedIDs.contains($0) }
        if let anchorID, !ids.contains(anchorID) { self.anchorID = nil }
        if ids.isEmpty { endSelection() }
    }

    func beginSelection() {
        guard !visible.isEmpty else { return }
        selecting = true
        navigating = true
        anchorID = selected?.id
    }

    func click(_ item: Clip, modifiers: NSEvent.ModifierFlags) {
        guard let i = visible.firstIndex(where: { $0.id == item.id }) else { return }
        if selecting || !modifiers.intersection([.command, .shift]).isEmpty {
            mark(item, range: modifiers.contains(.shift))
        } else {
            select(i)
        }
    }

    func mark(_ item: Clip, range: Bool = false) {
        let items = visible
        guard let i = items.firstIndex(where: { $0.id == item.id }) else { return }
        if !selecting {
            selecting = true
            if let anchorID, anchorID != item.id, items.contains(where: { $0.id == anchorID }) {
                addMarks([anchorID])
            }
        }
        if range {
            let anchor = items.firstIndex(where: { $0.id == anchorID }) ?? min(index, items.count - 1)
            anchorID = items[anchor].id
            addMarks(stride(from: anchor, through: i, by: i < anchor ? -1 : 1).map { items[$0].id })
        } else {
            anchorID = item.id
            if markedIDs.remove(item.id) != nil { selectionOrder.removeAll { $0 == item.id } }
            else { addMarks([item.id]) }
        }
        navigating = true
        index = i
    }

    private func addMarks(_ ids: [UUID]) {
        let added = ids.filter { !markedIDs.contains($0) }
        selectionOrder.append(contentsOf: added)
        markedIDs.formUnion(added)
    }

    func markAll() {
        guard selecting else { return }
        selectionOrder = visible.map(\.id)
        markedIDs = Set(selectionOrder)
    }

    func copySelection() {
        guard selecting, !demo else { return }
        if markedIDs.count == 1, let clip = visible.first(where: { markedIDs.contains($0.id) }) {
            choose(clip, copyOnly: true)
        } else if markedIDs.count > 1 {
            mergeCopy()
        } else {
            note = "请先选择要复制的记录"
        }
    }

    func requestDeletion() {
        guard selecting, deletion == nil else { return }
        let clips = visible.filter { markedIDs.contains($0.id) }
        guard !clips.isEmpty else { return }
        deletion = DeletionRequest(action: .selection, clips: clips)
    }

    func delete(_ item: Clip) {
        guard !locked, !selecting, deletion == nil,
              let current = visible.first(where: { $0.id == item.id }) else { return }
        let request = DeletionRequest(action: .single, clips: [current])
        if current.protected && !demo { deletion = request }
        else { confirmDeletion(request) }
    }

    func confirmDeletion(_ request: DeletionRequest) {
        guard !locked, selecting == (request.action == .selection || request.action == .unstar) else { return }
        // A copy can still be on the pasteboard when the user confirms.
        poll()
        deletion = nil
        var ids = Set(visible.filter(request.matches).map(\.id))
        if selecting { ids.formIntersection(markedIDs) }
        let skipped = request.count - ids.count
        guard !ids.isEmpty else {
            note = "记录已变化，已跳过全部 \(skipped) 条"
            return
        }
        if request.action == .unstar || request.action == .unstarSingle {
            setFavorites(ids, starred: false, skipped: skipped)
            return
        }
        let previous = selected?.id
        endSelection()
        rememberDeletion(ids)
        history.removeAll(in: ids)
        capacityWarning = ""
        refreshResults(keeping: previous)
        persistHistory()
        note = skipped == 0 ? "" : "已删除 \(ids.count) 条，跳过 \(skipped) 条已变化的记录"
        focus += 1
    }

    var allSelectedStarred: Bool {
        !markedIDs.isEmpty && !history.clips.contains { markedIDs.contains($0.id) && !$0.star }
    }

    func toggleSelectedFavorites() {
        guard !demo, !locked, selecting, deletion == nil else { return }
        let ids = markedIDs.intersection(visible.map(\.id))
        guard !ids.isEmpty else { return }
        if allSelectedStarred && prefs.storage == .favorites {
            deletion = DeletionRequest(action: .unstar, clips: visible.filter { ids.contains($0.id) })
        } else {
            setFavorites(ids, starred: !allSelectedStarred)
        }
    }

    private func setFavorites(_ ids: Set<UUID>, starred: Bool, skipped: Int = 0) {
        let previous = selected?.id
        var updated = history
        let changes = history.clips.filter { ids.contains($0.id) && $0.star != starred }
        guard !changes.isEmpty else { return }
        let now = Date()
        for clip in changes {
            guard updated.toggle(clip.id, now: now) else {
                note = starred ? "收藏空间不足，未更改收藏" : "历史空间不足，请先清理或提高上限"
                return
            }
        }
        history = updated
        refreshResults(keeping: previous)
        if markedIDs.isEmpty { endSelection(); focus += 1 }
        persistHistory()
        note = favoriteMessage(starred: starred, count: changes.count)
        if skipped > 0 { note += "，跳过 \(skipped) 条已变化的记录" }
    }

    func favoriteMessage(starred: Bool, count: Int) -> String {
        let action = starred ? "已收藏" : "已取消收藏"
        let summary = count == 1 ? action : "\(action) \(count) 条"
        return summary + (prefs.storage.keepsAfterQuit(starred: starred) ? " · 下次打开仍可用" : " · 退出 Memora 时清空")
    }

    func storageOutcome(for clips: [Clip]) -> String {
        let kept = clips.filter { prefs.storage.keepsAfterQuit(starred: $0.star) }.count
        if kept == 0 { return " · 退出 Memora 时清空" }
        if kept == clips.count { return " · 下次打开仍可用" }
        return " · 下次打开保留 \(kept) 条"
    }

    func startEditing(_ item: Clip) {
        guard !demo, !selecting, let text = item.editableText else { return }
        closePreview()
        if let i = visible.firstIndex(where: { $0.id == item.id }) { select(i) }
        note = ""
        beginDraft(text, sources: [item])
    }

    func copyDraft() {
        guard validateDraft(), let draft, !draft.isEmpty, !demo else { return }
        if choose(.plain(draft, from: "Memora"), copyOnly: true) { self.draft = nil; focus += 1 }
    }

    func handleEditorKey(_ event: NSEvent) -> NSEvent? {
        if event.keyCode == kVK_Escape {
            cancelDraft()
            return nil
        }
        guard event.modifierFlags.contains(.command) else { return event }
        if event.keyCode == kVK_ANSI_W { dismiss(); return nil }
        if event.keyCode == kVK_Return || event.keyCode == kVK_ANSI_KeypadEnter {
            if !event.isARepeat { copyDraft() }
            return nil
        }
        return routeTextShortcut(event) ? nil : event
    }

    // This menu-bar app has no standard Edit menu to route key equivalents.
    func routeTextShortcut(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.contains(.command), let view = panel.firstResponder as? NSTextView,
              view.isEditable else { return false }
        switch event.keyCode {
        case UInt16(kVK_ANSI_A): view.selectAll(nil)
        case UInt16(kVK_ANSI_C): view.copy(nil)
        case UInt16(kVK_ANSI_X): view.cut(nil)
        case UInt16(kVK_ANSI_V): view.pasteAsPlainText(nil)
        case UInt16(kVK_ANSI_Z):
            if event.modifierFlags.contains(.shift) { view.undoManager?.redo() }
            else { view.undoManager?.undo() }
        default: return false
        }
        return true
    }

    func copyPaths(_ item: Clip) {
        guard !demo, !item.files.isEmpty else { return }
        choose(.plain(item.files.map(\.path).joined(separator: "\n"), from: item.source), copyOnly: true)
    }

    func accessFiles(_ item: Clip, reveal: Bool) {
        guard !demo, let first = item.files.first else { return }
        if reveal && offerAvailableFiles(item, reveal: true) { return }
        guard item.files.allSatisfy({ $0.isFileURL && FileManager.default.fileExists(atPath: $0.path) }) else {
            note = "找不到原文件，可能已被移动或删除。仍可复制原路径。"
            return
        }
        if reveal {
            NSWorkspace.shared.activateFileViewerSelecting(item.files)
        } else if item.files.count != 1 || !NSWorkspace.shared.open(first) {
            note = "无法打开原文件"
            return
        }
        dismiss()
    }

    func copyPNG(_ item: Clip) {
        guard !demo else { return }
        guard let data = item.pngData else { note = "图片转换失败"; return }
        choose(Clip(kind: .picture, content: item.content, image: data), copyOnly: true)
    }

    func savePNG(_ item: Clip) {
        guard !demo, panel.attachedSheet == nil else { return }
        let dialog = NSSavePanel()
        dialog.allowedContentTypes = [.png]
        dialog.nameFieldStringValue = item.suggestedPNG
        dialog.canCreateDirectories = true
        dialog.beginSheetModal(for: panel) { [weak self] response in
            guard let self, response == .OK, let url = dialog.url else { return }
            self.exportPNG(item, to: url)
        }
    }

    func exportPNG(_ item: Clip, to url: URL) {
        guard !demo, url.isFileURL else { return }
        guard let data = item.pngData else { note = "图片转换失败"; return }
        do {
            try data.write(to: url, options: .atomic)
            feedback.display("已保存 PNG 图片")
        } catch {
            feedback.display("保存失败，请检查文件权限和磁盘空间", success: false)
        }
    }
}
