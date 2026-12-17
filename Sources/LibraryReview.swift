import Foundation

// Keep confirmation state independent of the clipboard payload and OCR updates.
struct LibraryReview: Equatable {
    struct Record: Equatable {
        let id: UUID
        let time: Date
        let size: Int
        let edited: Int
        let memo: Int?
        let title: Int?
        let star: Bool
        let work: Bool
        let pinned: Date?
        let expiry: Date?
        let groups: Set<UUID>?
    }
    let records: [Record]
    let groups: [ClipGroup]
    let scope: StorageScope
    let locked: Bool
    let undo: UUID?
    let draft: Int?
    let revision: Int?

    var favorites: Int { records.filter(\.star).count }
    var clearMessage: String {
        var message = locked ? "本机存档尚未解锁，无法统计其中的内容，清空将永久删除该存档。" :
            "将删除 \(records.count) 条记录（含 \(favorites) 条收藏、\(records.filter { $0.pinned != nil }.count) 条置顶）和 \(groups.count) 个分组。"
        if draft != nil { message += "未保存的草稿也将丢弃。" }
        if undo != nil { message += "删除撤销也会失效。" }
        return message + "本机存档会一并删除，无法撤销。系统剪贴板、原文件和导出的备份不受影响。"
    }

    func impact(_ target: StorageScope) -> String {
        if locked { return "警告：存档未解锁，继续将永久删除其中所有内容。" }
        let persisted = target == .session ? 0 : target == .favorites ? favorites : records.count
        var message = "切换后加密保存 \(persisted) 条，仅本次可用 \(records.count - persisted) 条。"
        if target == .all { message += "现有普通记录从切换时起算保留期，手动到期时间不变。" }
        if undo != nil { message += "之前的删除将无法撤销。" }
        return message
    }
}

@MainActor extension Controller {
    func reviewLibrary() -> LibraryReview {
        LibraryReview(records: history.clips.map {
            .init(id: $0.id, time: $0.time, size: $0.size, edited: $0.content.hashValue,
                  memo: $0.memo?.hashValue, title: $0.title?.hashValue, star: $0.star, work: $0.work,
                  pinned: $0.pinnedAt, expiry: $0.expiresAt, groups: $0.groupIDs)
        }, groups: groups, scope: prefs.storage, locked: locked, undo: undoBatch?.id, draft: draft?.hashValue,
        revision: recording && !demo ? pasteboard.changeCount : nil)
    }

    func prepareClear() {
        poll()
        clearReview = reviewLibrary()
    }

    func matchesReview(_ review: LibraryReview) -> Bool {
        poll()
        guard !interfaceLocked, review == reviewLibrary() else {
            let message = "记录或设置已变化，本次操作已取消，请重新确认"
            note = message
            if settingsWindow?.isVisible == true { feedback.display(message, success: false) }
            return false
        }
        return true
    }

    func confirmClearHistory() {
        defer { clearReview = nil }
        guard let clearReview, matchesReview(clearReview) else { return }
        clearHistory()
    }
}
