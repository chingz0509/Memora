import AppKit
import Carbon.HIToolbox
import UniformTypeIdentifiers

struct DeletionRequest: Identifiable {
    let id = UUID()
    let ids: Set<UUID>
    let protectedCount: Int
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

    func requestDeletion() {
        guard selecting, deletion == nil else { return }
        let clips = visible.filter { markedIDs.contains($0.id) }
        guard !clips.isEmpty else { return }
        deletion = DeletionRequest(ids: Set(clips.map(\.id)), protectedCount: clips.filter(\.protected).count)
    }

    func confirmDeletion(_ request: DeletionRequest) {
        guard selecting else { return }
        // Never use positions here. New captures can arrive during confirmation.
        let ids = request.ids.intersection(markedIDs).intersection(visible.map(\.id))
        endSelection()
        guard !ids.isEmpty else { return }
        history.removeAll(in: ids)
        capacityWarning = ""
        index = min(index, max(0, visible.count - 1))
        persistHistory()
        note = "已删除 \(ids.count) 条记录"
        focus += 1
    }

    func startEditing(_ item: Clip) {
        guard !demo, !selecting, let text = item.editableText else { return }
        closePreview()
        if let i = visible.firstIndex(where: { $0.id == item.id }) { select(i) }
        note = ""
        draft = text
    }

    func copyDraft() {
        guard let draft, !draft.isEmpty, !demo else { return }
        choose(.plain(draft, from: "Memora"), copyOnly: true)
    }

    func handleEditorKey(_ event: NSEvent) -> NSEvent? {
        if event.keyCode == kVK_Escape {
            draft = nil
            focus += 1
            return nil
        }
        guard event.modifierFlags.contains(.command) else { return event }
        if event.keyCode == kVK_ANSI_W { dismiss(); return nil }
        if event.keyCode == kVK_Return || event.keyCode == kVK_ANSI_KeypadEnter {
            if !event.isARepeat { copyDraft() }
            return nil
        }
        // This menu-bar app has no standard Edit menu to route key equivalents.
        guard let view = panel.firstResponder as? NSTextView else { return event }
        switch event.keyCode {
        case UInt16(kVK_ANSI_A): view.selectAll(nil)
        case UInt16(kVK_ANSI_C): view.copy(nil)
        case UInt16(kVK_ANSI_X): view.cut(nil)
        case UInt16(kVK_ANSI_V): view.pasteAsPlainText(nil)
        case UInt16(kVK_ANSI_Z):
            if event.modifierFlags.contains(.shift) { view.undoManager?.redo() }
            else { view.undoManager?.undo() }
        default: return event
        }
        return nil
    }

    func copyPaths(_ item: Clip) {
        guard !demo, !item.files.isEmpty else { return }
        choose(.plain(item.files.map(\.path).joined(separator: "\n"), from: item.source), copyOnly: true)
    }

    func accessFiles(_ item: Clip, reveal: Bool) {
        guard !demo, let first = item.files.first else { return }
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
        dialog.nameFieldStringValue = "Memora.png"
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
