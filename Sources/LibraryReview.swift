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

        init(_ clip: Clip) {
            id = clip.id
            time = clip.time
            size = clip.size
            edited = clip.content.hashValue
            memo = clip.memo?.hashValue
            title = clip.title?.hashValue
            star = clip.star
            work = clip.work
            pinned = clip.pinnedAt
            expiry = clip.expiresAt
            groups = clip.groupIDs
        }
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

struct StorageScopeChange: Identifiable {
    let id = UUID()
    let target: StorageScope
    let review: LibraryReview

    var destructive: Bool { target == .session || review.scope == .all }
    var title: String { "切换为「\(target.rawValue)」？" }
    var message: String {
        let warning: String
        if target == .session {
            warning = "本机存档将立即删除。当前历史和分组在退出前仍可使用。"
        } else if destructive {
            warning = "未收藏的记录将从本机存档移除，退出前仍可使用。"
        } else {
            warning = "当前记录和之后复制的内容都会按这个范围保存。"
        }
        return review.impact(target) + "\n" + warning
    }
}

@MainActor extension Controller {
    func reviewLibrary() -> LibraryReview {
        LibraryReview(records: history.clips.map(LibraryReview.Record.init), groups: groups, scope: prefs.storage,
                      locked: locked, undo: undoBatch?.id, draft: draft?.hashValue,
                      revision: recording && !demo ? pasteboard.changeCount : nil)
    }

    func planStorageChange(to target: StorageScope) -> StorageScopeChange? {
        guard !demo, target != prefs.storage else { return nil }
        poll()
        return StorageScopeChange(target: target, review: reviewLibrary())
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
