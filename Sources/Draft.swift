import Foundation

struct DraftContext {
    let original: String
    let ids: Set<UUID>
    let editableID: UUID?
    let captured: Date?
    var expiry: Date?
    var heading: String { ids.isEmpty ? "新建文字" : ids.count > 1 ? "合并后编辑" : "编辑文字" }
}

@MainActor extension Controller {
    var draftChanged: Bool { draft.map { $0 != (draftContext?.original ?? "") } ?? false }

    func cancelDraft() {
        if draftChanged { discardPrompt = true }
        else { discardDraft() }
    }

    func discardDraft() {
        draft = nil
        focus += 1
        updateExpiryTimer()
    }

    func newDraft() {
        guard !demo, !locked, draft == nil else { return }
        closePreview()
        endSelection()
        note = ""
        beginDraft("", sources: [])
    }

    func beginDraft(_ text: String, sources: [Clip]) {
        let single = sources.count == 1 ? sources.first : nil
        draftContext = DraftContext(original: text, ids: Set(sources.map(\.id)),
            editableID: single?.kind == .picture ? nil : single?.id, captured: single?.time,
            expiry: sources.compactMap(\.expiresAt).min())
        draft = text
        updateExpiryTimer()
    }

    @discardableResult func validateDraft() -> Bool {
        if let context = draftContext {
            let earliest = history.clips.lazy.filter { context.ids.contains($0.id) }.compactMap(\.expiresAt).min()
            if let earliest, earliest < (context.expiry ?? .distantFuture) { draftContext?.expiry = earliest }
        }
        guard let expiry = draftContext?.expiry, expiry <= Date() else { return !locked }
        draft = nil
        note = "原记录已到期，草稿已清除"
        focus += 1
        return false
    }

    func saveDraft() { commitDraft() }

    func commitDraft(replacing: Bool = false, copy: Bool = false) {
        guard !demo, validateDraft(), let draft else { return }
        guard !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, draft.utf8.count <= 524288 else {
            note = "请填写内容，最多 512 KiB"
            return
        }
        poll()
        guard validateDraft() else { return }
        var item = Clip.plain(draft, from: "Memora")
        item.expiresAt = draftContext?.expiry
        if replacing {
            guard let context = draftContext, let id = context.editableID,
                  let original = history.clips.first(where: { $0.id == id && !$0.expired }),
                  original.time == context.captured && original.content == context.original else {
                note = "原记录已变化，请另存或重新编辑"
                return
            }
            let kind = item.kind
            item = original
            item.kind = kind
            item.content = draft
            item.rtf = nil
            item.html = nil
            item.companionImage = nil
            item.imageFirst = nil
            item.pasteFormatsCapturedTogether = nil
            item.parts = nil
            item.linkLabel = nil
            item.formatLimited = nil
            item.title = nil
            item.siteIcon = nil
            item.linkPreview = nil
        }
        let identity = item.identity
        guard !history.clips.contains(where: { $0.id != item.id && $0.identity == identity }) else {
            note = "已有相同内容，未重复保存"
            return
        }
        if replacing {
            let id = item.id
            let updated = history.clips.map { $0.id == id ? item : $0 }
            guard history.replaceExactly(updated) else { note = "空间不足，原记录未改动"; return }
            persistHistory()
        } else {
            guard history.regularCount < history.limit, history.used + item.size <= history.budget else {
                note = "历史已满，请先释放空间或选择复制"
                return
            }
            guard insertClip(item) else { return }
        }
        self.draft = nil
        query = ""
        resetFilters()
        tab = .history
        refreshResults(keeping: item.id)
        let action = replacing ? "已更新原记录" : "已另存"
        switch prefs.storage {
        case .session: note = action + "，退出后清空"
        case .favorites: note = action + (item.star ? "，收藏将在退出后保留" : "，加星后才会在退出时保留")
        case .all: note = replacing ? action : "已另存为新记录"
        }
        focus += 1
        if copy {
            let message = note
            if choose(item, copyOnly: true) { feedback.display(message + " · 已复制") }
        }
    }
}
