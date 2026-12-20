import AppKit
import CryptoKit

enum Kind: String, CaseIterable, Codable {
    case text = "文本", link = "链接", picture = "图片", files = "文件", color = "颜色"
    var icon: String {
        switch self {
        case .text: return "text.alignleft"
        case .link: return "link"
        case .picture: return "photo"
        case .files: return "folder"
        case .color: return "paintpalette"
        }
    }
}

enum ShelfTab: Hashable {
    case history, pinned, favorites, work, group(UUID)
}

struct ClipGroup: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
}

struct Clip: Identifiable, Codable {
    // Derived text and transient UI images never belong to the archive.
    enum CodingKeys: String, CodingKey {
        case companionImage, imageFirst, pasteFormatsCapturedTogether, expiresAt, usedAt, pinnedAt, favoriteAt, favoriteRank, memo, siteIcon
        case id, kind, content, image, files, source, time, star, work, title, unprotectedAt, groupIDs, rtf, html
    }
    fileprivate(set) var id = UUID()
    var kind: Kind
    var content: String
    var image: Data? = nil
    var files: [URL] = []
    var source: String = ""
    var time = Date()
    var star = false
    var work = false
    var unprotectedAt: Date?
    var groupIDs: Set<UUID>?
    var rtf: Data?
    var html: Data?
    var expiresAt: Date?
    var expired: Bool { expiresAt.map { $0 <= Date() } ?? false }
    var usedAt: Date?
    var pinnedAt: Date?
    var favoriteAt: Date?
    var favoriteRank: Int?
    var memo: String?
    var companionImage: Data?
    // nil means two representations of one pasteboard item.
    var imageFirst: Bool?
    var pasteFormatsCapturedTogether: Bool?
    var hasFormatting: Bool { rtf != nil || html != nil || companionImage != nil }
    var canPasteRichText: Bool { hasFormatting && pasteFormatsCapturedTogether == true }
    var protected: Bool { pinnedAt != nil || star || work || groupIDs?.isEmpty == false }
    var sourceIcon: NSImage?
    var linkPreview: NSImage?
    var title: String?
    var siteIcon: Data?
    enum Recognition: Equatable {
        case pending, finished(String), failed
    }
    var recognition: Recognition = .pending
    var recognizedText: String? {
        guard case let .finished(text) = recognition, !text.isEmpty else { return nil }
        return text
    }
    var size: Int {
        let memoSize = (memo?.utf8.count ?? 0) + (title?.utf8.count ?? 0) + (siteIcon?.count ?? 0)
        let formats = (rtf?.count ?? 0) + (html?.count ?? 0) + (companionImage?.count ?? 0)
        let paths = files.reduce(0) { $0 + $1.absoluteString.utf8.count }
        return (image?.count ?? 0) + content.utf8.count + formats + paths + memoSize
    }
    var identity: Data {
        var hash = SHA256()
        hash.update(data: Data(kind.rawValue.utf8))
        if let image { hash.update(data: image) }
        else if !files.isEmpty {
            for url in files { hash.update(data: Data((url.absoluteString + "\0").utf8)) }
        } else {
            hash.update(data: Data(content.utf8))
            // A plain copy must never inherit hidden markup from an earlier copy.
            if hasFormatting {
                hash.update(data: Data([0xff]))
                if let rtf { hash.update(data: Data([1])); hash.update(data: Data(SHA256.hash(data: rtf))) }
                if let companionImage {
                    hash.update(data: Data([3, imageFirst.map { $0 ? 1 : 2 } ?? 0]))
                    hash.update(data: Data(SHA256.hash(data: companionImage)))
                }
                if let html { hash.update(data: Data([2])); hash.update(data: Data(SHA256.hash(data: html))) }
            }
        }
        return Data(hash.finalize())
    }
    func withFreshID() -> Clip {
        var copy = self
        copy.id = UUID()
        return copy
    }

    static func plain(_ s: String, from source: String) -> Clip {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        var kind: Kind
        if trimmed.range(of: "^#[a-fA-F0-9]{6}$", options: .regularExpression) != nil { kind = .color }
        else if !trimmed.contains(where: { $0.isWhitespace }),
                let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
                ["http","https"].contains(scheme), url.host != nil { kind = .link }
        else { kind = .text }
        return Clip(kind: kind, content: s, source: source)
    }
}

// Keep the searchable representation in memory only. Share original storage when unchanged.
enum SearchIndex {
    static func fold(_ text: String) -> String {
        let folded = text.folding(options: .caseInsensitive, locale: nil).precomposedStringWithCanonicalMapping
        return text.utf8.elementsEqual(folded.utf8) ? text : folded
    }

    static func contains(_ text: String, term: String) -> Bool {
        guard !term.isEmpty, text.utf8.count >= term.utf8.count else { return false }
        return text.utf8.withContiguousStorageIfAvailable { bytes in
            term.utf8.withContiguousStorageIfAvailable { needle in
                memmem(bytes.baseAddress!, bytes.count, needle.baseAddress!, needle.count) != nil
            } ?? text.contains(term)
        } ?? text.contains(term)
    }
}

struct History {
    var clips: [Clip] = []
    private var index: [UUID: String] = [:]
    private var keys: [UUID:Data] = [:]
    var limit = 100
    var budget: Int
    static let favoriteLimit = 500
    static let favoriteBudget = 256 * 1024 * 1024
    var regularCount: Int { clips.lazy.filter { !$0.star }.count }
    var used: Int { clips.lazy.filter { !$0.star }.reduce(0) { $0 + $1.size } }
    var favoriteBytes: Int { clips.lazy.filter(\.star).reduce(0) { $0 + $1.size } }
    var protectedBytes: Int { clips.lazy.filter { $0.protected && !$0.star }.reduce(0) { $0 + $1.size } }
    func fitsChange(from old: Clip, to new: Clip) -> Bool {
        let delta = new.size - old.size
        return delta <= 0 || (new.star ? favoriteBytes + delta <= Self.favoriteBudget : used + delta <= budget)
    }
    init(limit: Int = 100, budget: Int = 64 * 1024 * 1024) {
        self.limit = limit
        self.budget = budget
    }
    func pruningIDs(days: Int, now: Date = Date(), promoteUsed: Bool = false) -> Set<UUID> {
        let cutoff = now.addingTimeInterval(-Double(days) * 86400)
        let due = Set(clips.lazy.filter { clip in
            if let expiry = clip.expiresAt { return expiry <= now }
            return days > 0 && !clip.protected && (clip.unprotectedAt ?? clip.time) < cutoff
        }.map(\.id))
        let remaining = due.isEmpty ? clips : clips.filter { !due.contains($0.id) }
        return due.union(capacityRemovals(from: remaining, promoteUsed: promoteUsed))
    }

    mutating func prune(days: Int, now: Date = Date(), promoteUsed: Bool = false) {
        let ids = pruningIDs(days: days, now: now, promoteUsed: promoteUsed)
        if !ids.isEmpty { removeAll(in: ids) }
    }

    // Ties keep the original oldest-first order. Manual expiry is independent of use.
    static func evictionOrder(_ items: [Clip], promoteUsed: Bool) -> [Clip] {
        let candidates = items.reversed().filter { !$0.protected }
        guard promoteUsed else { return candidates }
        return candidates.sorted { ($0.usedAt ?? $0.time) < ($1.usedAt ?? $1.time) }
    }

    private func capacityRemovals(from items: [Clip], promoteUsed: Bool, keeping incoming: UUID? = nil) -> Set<UUID> {
        let regular = items.lazy.filter { !$0.star }
        let count = regular.count
        var bytes = regular.reduce(0) { $0 + $1.size }
        guard count > limit || bytes > budget else { return [] }
        var removals = Set<UUID>()
        for item in Self.evictionOrder(items, promoteUsed: promoteUsed) where item.id != incoming {
            if count - removals.count <= limit && bytes <= budget { break }
            bytes -= item.size
            removals.insert(item.id)
        }
        return removals
    }

    private mutating func trim(promoteUsed: Bool, keeping incoming: UUID? = nil) {
        let ids = capacityRemovals(from: clips, promoteUsed: promoteUsed, keeping: incoming)
        if !ids.isEmpty { removeAll(in: ids) }
    }
    @discardableResult
    mutating func insert(_ clip: Clip, promoteUsed: Bool = false) -> Bool {
        var fresh = clip
        let key = fresh.identity
        let old = clips.first(where: { keys[$0.id] == key })
        if let old {
            // A repeated copy moves the same card. Keep selection, group actions and OCR attached.
            fresh.id = old.id
            fresh.expiresAt = old.expiresAt
            fresh.star = old.star
            fresh.work = old.work
            fresh.pinnedAt = old.pinnedAt
            fresh.memo = old.memo
            fresh.title = fresh.title ?? old.title
            fresh.siteIcon = fresh.siteIcon ?? old.siteIcon
            fresh.favoriteAt = old.favoriteAt
            fresh.favoriteRank = old.favoriteRank
            fresh.groupIDs = old.groupIDs
            if case .finished = old.recognition { fresh.recognition = old.recognition }
        }
        // Reject before evicting anything if even removing every regular clip
        // would leave too little room. Protected clips also load above a lowered limit.
        if fresh.star {
            let others = clips.lazy.filter { $0.star && $0.id != old?.id }
            guard others.count < Self.favoriteLimit,
                  others.reduce(fresh.size, { $0 + $1.size }) <= Self.favoriteBudget else { return false }
        } else if !fresh.protected {
            let reserved = clips.lazy.filter { $0.protected && !$0.star }
            guard reserved.count < limit, reserved.reduce(fresh.size, { $0 + $1.size }) <= budget else { return false }
        }
        if let old { remove(old.id) }
        clips.insert(fresh, at: 0)
        keys[fresh.id] = key
        index[fresh.id] = SearchIndex.fold(fresh.content)
        trim(promoteUsed: promoteUsed, keeping: fresh.id)
        return true
    }
    // Install a complete change only if it fits, without trimming unrelated records.
    mutating func replaceExactly(_ items: [Clip]) -> Bool {
        let favorites = items.lazy.filter(\.star)
        let regular = items.lazy.filter { !$0.star }
        guard favorites.count <= Self.favoriteLimit, favorites.reduce(0, { $0 + $1.size }) <= Self.favoriteBudget,
              regular.count <= limit, regular.reduce(0, { $0 + $1.size }) <= budget else { return false }
        var nextKeys: [UUID:Data] = [:]
        var identities = Set<Data>()
        var nextIndex: [UUID:String] = [:]
        for item in items {
            let key = item.identity
            guard nextKeys[item.id] == nil, identities.insert(key).inserted else { return false }
            nextKeys[item.id] = key
            if keys[item.id] == key, let cached = index[item.id] {
                nextIndex[item.id] = cached
            } else {
                nextIndex[item.id] = SearchIndex.fold(item.content)
            }
        }
        clips = items
        keys = nextKeys
        index = nextIndex
        return true
    }

    mutating func relocate(_ id: UUID, index: Int, old: URL, new: URL) -> Bool {
        guard let i = clips.firstIndex(where: { $0.id == id }), clips[i].kind == .files,
              clips[i].files.indices.contains(index), clips[i].files[index] == old,
              new.isFileURL, !clips[i].files.contains(new),
              !FileManager.default.fileExists(atPath: old.path),
              FileManager.default.fileExists(atPath: new.path) else { return false }
        var item = clips[i]
        item.files[index] = new
        item.content = item.files.map(\.lastPathComponent).joined(separator: "\n")
        let key = item.identity
        guard !keys.values.contains(key), fitsChange(from: clips[i], to: item) else { return false }
        clips[i] = item
        keys[id] = key
        self.index[id] = SearchIndex.fold(item.content)
        return true
    }

    mutating func remove(_ id: UUID) {
        clips.removeAll { $0.id == id }
        keys.removeValue(forKey: id)
        index.removeValue(forKey: id)
    }
    mutating func removeAll(in ids: Set<UUID>) {
        clips.removeAll { ids.contains($0.id) }
        for id in ids {
            keys.removeValue(forKey: id)
            index.removeValue(forKey: id)
        }
    }
    @discardableResult
    mutating func toggle(_ id: UUID, now: Date = Date()) -> Bool {
        guard toggleProtection(id, flag: \.star, now: now),
              let i = clips.firstIndex(where: { $0.id == id }) else { return false }
        let adding = clips[i].star
        clips[i].favoriteAt = adding ? now : nil
        clips[i].favoriteRank = nil
        return true
    }
    @discardableResult
    mutating func toggleWork(_ id: UUID, now: Date = Date()) -> Bool {
        toggleProtection(id, flag: \.work, now: now)
    }
    private mutating func toggleProtection(_ id: UUID, flag: WritableKeyPath<Clip, Bool>, now: Date) -> Bool {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return false }
        var item = clips[i]
        item[keyPath: flag].toggle()
        // Never turn the only evictable clip into an immediate deletion.
        if item.star != clips[i].star {
            if item.star {
                guard clips.count - regularCount < Self.favoriteLimit,
                      favoriteBytes + item.size <= Self.favoriteBudget else { return false }
            } else {
                guard regularCount < limit, used + item.size <= budget else { return false }
            }
        } else if !item.protected && (regularCount > limit || used > budget) { return false }
        item.unprotectedAt = item.protected ? nil : now
        clips[i] = item
        return true
    }
    func search(_ q: String, tab: ShelfTab, kind: Kind? = nil, groups: [ClipGroup] = [], source: String? = nil, interval: Range<Date>? = nil) -> [Clip] {
        let terms = q.split(whereSeparator: \.isWhitespace).map(String.init)
        if terms.isEmpty && tab == .history && kind == nil && source == nil && interval == nil { return clips }
        let folded = terms.map(SearchIndex.fold)
        let groupMatches = terms.map { term in
            Set(groups.lazy.filter { $0.name.localizedCaseInsensitiveContains(term) }.map(\.id))
        }
        return clips.filter { item in
            if let source, item.source != source { return false }
            if let interval, !interval.contains(item.time) { return false }
            if let kind, item.kind != kind { return false }
            if tab == .pinned && item.pinnedAt == nil { return false }
            if tab == .favorites && !item.star { return false }
            if tab == .work && !item.work { return false }
            if case let .group(id) = tab, item.groupIDs?.contains(id) != true { return false }
            return terms.indices.allSatisfy { i in
                let term = terms[i]
                if let ids = item.groupIDs, !ids.isDisjoint(with: groupMatches[i]) { return true }
                if item.pinnedAt != nil && "置顶".contains(term) || item.star && "收藏".contains(term) || item.work && "工作".contains(term) ||
                    item.canPasteRichText && "富文本".contains(term) { return true }
                if let indexed = index[item.id] {
                    if SearchIndex.contains(indexed, term: folded[i]) { return true }
                } else if item.content.localizedCaseInsensitiveContains(term) { return true }
                if item.memo?.localizedCaseInsensitiveContains(term) == true ||
                    item.source.localizedCaseInsensitiveContains(term) || item.kind.rawValue.localizedCaseInsensitiveContains(term) ||
                    item.title?.localizedCaseInsensitiveContains(term) == true ||
                    item.recognizedText?.localizedCaseInsensitiveContains(term) == true { return true }
                return item.files.contains { $0.path.localizedCaseInsensitiveContains(term) }
            }
        }
    }
}
