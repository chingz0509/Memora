import SwiftUI

struct PartialFiles: Identifiable {
    let id = UUID()
    let original: Clip
    let available: [URL]
    let reveal: Bool
    let sequenceSession: UUID?
}

extension Clip {
    var webURL: URL? {
        guard kind == .link, let url = URL(string: content.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(), ["https","http"].contains(scheme),
              let host = url.host, !host.isEmpty else { return nil }
        return url
    }
    var availableFiles: [URL] {
        files.filter { $0.isFileURL && FileManager.default.fileExists(atPath: $0.path) }
    }
}

@MainActor extension Controller {
    func recordUse(_ id: UUID) {
        guard prefs.promoteUsed == true, !demo, !locked,
              let i = history.clips.firstIndex(where: { $0.id == id }) else { return }
        let prior = selected?.id
        history.clips[i].usedAt = Date()
        history.clips[i].sessionUses += 1
        refreshResults(keeping: prior)
        persistHistory()
    }

    var allSelectedPinned: Bool {
        !markedIDs.isEmpty && !history.clips.contains { markedIDs.contains($0.id) && $0.pinnedAt == nil }
    }
    func pinSelection() {
        guard !demo, !locked, selecting, !markedIDs.isEmpty else { return }
        let previous = selected?.id
        let adding = !allSelectedPinned
        let now = Date()
        var clips = history.clips
        for i in clips.indices where markedIDs.contains(clips[i].id) {
            if adding && clips[i].pinnedAt != nil { continue }
            clips[i].pinnedAt = adding ? now : nil
            if !clips[i].protected && (history.regularCount > history.limit || history.used > history.budget) {
                note = "取消置顶会导致清理，请提高上限"
                return
            }
            clips[i].unprotectedAt = clips[i].protected ? nil : now
        }
        history.clips = clips
        refreshResults(keeping: previous)
        persistHistory()
        note = adding ? "已置顶所选记录" + storageOutcome(for: clips.filter { markedIDs.contains($0.id) })
                      : "已取消所选记录的置顶"
    }

    func offerAvailableFiles(_ item: Clip, reveal: Bool, session: UUID? = nil) -> Bool {
        let available = item.availableFiles
        guard available.count < item.files.count else { return false }
        if available.isEmpty {
            let message = "操作失败，找不到原文件，请重新定位或复制路径"
            if session != nil { reportPasteFailure(message) }
            else { note = message }
        } else {
            if session != nil, panel?.isVisible == false { show() }
            partialFiles = PartialFiles(original: item, available: available, reveal: reveal, sequenceSession: session)
        }
        return true
    }
    func confirmPartial(_ request: PartialFiles) {
        if let session = request.sequenceSession {
            guard sequenceSession == session, sequenceIDs.first == request.original.id, pendingPaste == nil else {
                note = "队列已变化，请重试"
                return
            }
        }
        guard !demo, !locked, history.clips.contains(where: {
            $0.id == request.original.id && $0.files == request.original.files
        }), request.original.availableFiles == request.available else {
            note = "文件状态已变化，请重试"
            return
        }
        var subset = request.original
        subset.files = request.available
        subset.content = subset.files.map(\.lastPathComponent).joined(separator: "\n")
        if request.reveal { accessFiles(subset, reveal: true) }
        else { choose(subset, copyOnly: true, sequenceID: request.sequenceSession == nil ? nil : subset.id) }
    }
}

struct LinkCommands: View {
    @ObservedObject var model: Controller
    let clip: Clip
    var body: some View {
        if let url = clip.webURL, let host = url.host {
            Button("在浏览器中打开") {
                if NSWorkspace.shared.open(url) {
                    model.recordUse(clip.id)
                    if !model.keepOpen { model.dismiss() }
                } else { model.note = "无法打开链接" }
            }
            Button("联网获取标题和网站图标…") { model.linkRequest = clip }
                .disabled(model.fetchingLinks.contains(clip.id))
            Button("复制网址") {
                var address = clip
                address.linkLabel = nil
                model.choose(address, copyOnly: true, plainOnly: true)
            }
            Button("复制域名") { model.choose(.plain(host, from: clip.source), copyOnly: true) }
        }
    }
}

// A dedicated handle keeps drag initiation separate from selection and double-click.
struct ClipDragHandle: NSViewRepresentable {
    let clip: Clip
    let model: Controller
    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ view: Handle, context: Context) {
        view.model = model
        view.clip = clip
        view.image = NSImage(systemSymbolName: "arrow.up.right.square", accessibilityDescription: "拖出内容")
        view.toolTip = "拖到其他应用，文件按原文件拖出"
    }

    final class Handle: NSImageView, NSDraggingSource {
        var clip: Clip?
        weak var model: Controller?
        override func mouseDown(with event: NSEvent) {}
        override func mouseDragged(with event: NSEvent) {
            guard let clip, let model, !model.demo, !model.locked, !clip.expired, !model.selecting else { return }
            let writers: [NSPasteboardWriting]
            if !clip.files.isEmpty {
                guard clip.availableFiles.count == clip.files.count else {
                    model.note = "部分文件失效，请先重新定位或复制可用文件"
                    return
                }
                writers = clip.files.map { $0 as NSURL }
            } else if let data = clip.image, let picture = NSImage(data: data) {
                writers = [picture]
            } else { writers = [clip.content as NSString] }
            let items = writers.map { writer -> NSDraggingItem in
                let item = NSDraggingItem(pasteboardWriter: writer)
                item.setDraggingFrame(bounds, contents: image)
                return item
            }
            beginDraggingSession(with: items, event: event, source: self)
        }
        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }
        func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
            if operation.contains(.copy), let clip { model?.recordUse(clip.id) }
        }
    }
}
