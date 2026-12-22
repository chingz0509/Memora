import AppKit
import CryptoKit
import Vision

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

// Each part represents one pasteboard item. Never borrow a format from a neighboring item.
struct PastePart: Codable {
    var text: String?
    var url: String?
    var title: String?
    var rtf: Data?
    var html: Data?
    var image: Data?

    var kind: Kind { Clip.plain(url ?? text ?? "", from: "").kind }
    private var storedTextBytes: Int { (text?.utf8.count ?? 0) + (url?.utf8.count ?? 0) + (title?.utf8.count ?? 0) }
    var textBytes: Int {
        // The same URL may be offered as both text and a URL on the pasteboard.
        guard let url, let text, url == text || url == text.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return storedTextBytes
        }
        return storedTextBytes - url.utf8.count
    }
    var richBytes: Int { (rtf?.count ?? 0) + (html?.count ?? 0) }
    var bytes: Int { storedTextBytes + richBytes + (image?.count ?? 0) }
}

struct Clip: Identifiable, Codable {
    // Derived text and transient UI images never belong to the archive.
    enum CodingKeys: String, CodingKey {
        case parts, linkLabel, formatLimited, companionImage, imageFirst, pasteFormatsCapturedTogether, expiresAt, usedAt, pinnedAt, favoriteAt, favoriteRank, memo, siteIcon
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
    var memo: String? { didSet { refreshExtraSearch() } }
    var parts: [PastePart]?
    var linkLabel: String?
    var formatLimited: Bool?
    var companionImage: Data?
    // nil means two representations of one pasteboard item.
    var imageFirst: Bool?
    var pasteFormatsCapturedTogether: Bool?
    var hasFormatting: Bool { (parts != nil && image == nil) || linkLabel != nil || rtf != nil || html != nil || companionImage != nil }
    var canPasteRichText: Bool { hasFormatting && (pasteFormatsCapturedTogether == true || parts != nil || linkLabel != nil) }
    var protected: Bool { pinnedAt != nil || star || work || groupIDs?.isEmpty == false }
    var sourceIcon: NSImage?
    var linkPreview: NSImage?
    var title: String? { didSet { refreshExtraSearch() } }
    var siteIcon: Data?
    enum Recognition: Equatable {
        case pending, finished(String, lines: [VNRecognizedText] = []), failed
    }
    var recognition: Recognition = .pending { didSet { refreshExtraSearch() } }
    private(set) var extraSearch: SearchIndex?
    mutating func refreshExtraSearch() {
        let values = [memo, title, recognizedText].compactMap { $0 }
        extraSearch = values.isEmpty ? nil : SearchIndex(values.map { String($0.prefix(SearchIndex.sampleLimit)) }.joined(separator: "\n"))
    }
    var recognizedText: String? {
        guard case let .finished(text, _) = recognition, !text.isEmpty else { return nil }
        return text
    }
    var size: Int {
        let memoSize = (memo?.utf8.count ?? 0) + (title?.utf8.count ?? 0) + (siteIcon?.count ?? 0)
        let formats = (rtf?.count ?? 0) + (html?.count ?? 0) + (companionImage?.count ?? 0)
        let paths = files.reduce(0) { $0 + $1.absoluteString.utf8.count }
        let extra = (linkLabel?.utf8.count ?? 0) + (parts?.reduce(0) { $0 + $1.bytes } ?? 0)
        return (image?.count ?? 0) + content.utf8.count + formats + paths + memoSize + extra
    }
    var identity: Data {
        var hash = SHA256()
        hash.update(data: Data(kind.rawValue.utf8))
        if let parts {
            hash.update(data: Data([0xfe]))
            for part in parts {
                let fields: [Data?] = [part.text.map { Data($0.utf8) }, part.url.map { Data($0.utf8) },
                                       part.title.map { Data($0.utf8) }, part.rtf, part.html, part.image]
                for field in fields {
                    if let field { hash.update(data: Data([1]) + Data(SHA256.hash(data: field))) }
                    else { hash.update(data: Data([0])) }
                }
            }
        } else if let image { hash.update(data: image) }
        else if !files.isEmpty {
            for url in files { hash.update(data: Data((url.absoluteString + "\0").utf8)) }
        } else {
            hash.update(data: Data(content.utf8))
            // A plain copy must never inherit hidden markup from an earlier copy.
            if hasFormatting {
                hash.update(data: Data([0xff]))
                if let linkLabel { hash.update(data: Data([4]) + Data(SHA256.hash(data: Data(linkLabel.utf8)))) }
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
    var validPayload: Bool {
        guard (linkLabel?.utf8.count ?? 0) <= 524288, linkLabel == nil || kind == .link else { return false }
        guard let parts else { return true }
        return (2...100).contains(parts.count) && files.isEmpty && rtf == nil && html == nil &&
            companionImage == nil && parts.allSatisfy { part in
                (part.text != nil || part.image != nil) &&
                (part.url.map { Clip.plain($0, from: "").kind == .link } ?? true)
            } && parts.reduce(0, { $0 + $1.textBytes }) <= 524288 &&
            parts.reduce(0, { $0 + $1.richBytes }) <= 2 * 1024 * 1024 &&
            parts.reduce(0, { $0 + ($1.image?.count ?? 0) }) <= 16 * 1024 * 1024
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
struct SearchIndex {
    // Exact matches always search the full value. Bound the more expensive
    // phonetic and loose matching to the piece users can reasonably scan.
    let folded: String
    let sample: String
    let phonetics: Phonetics
    static let sampleLimit = 512

    init(_ value: String) {
        folded = Self.fold(value)
        sample = String(folded.prefix(Self.sampleLimit))
        phonetics = Phonetics(sample)
    }

    // Only visible text needs offsets. Always map from the original, never the folded index.
    struct Phonetics {
        private var full = "", short = ""
        private var fullMap = [NSRange](), shortMap = [NSRange]()

        init(_ value: String, mapping: Bool = false) {
            guard value.unicodeScalars.contains(where: { $0.properties.isIdeographic }) else { return }
            var offset = 0
            for character in value {
                let length = character.utf16.count
                let span = NSRange(location: offset, length: length)
                offset += length
                guard let scalar = character.unicodeScalars.first, scalar.properties.isIdeographic else {
                    if full.last != " " {
                        full.append(" "); short.append(" ")
                        if mapping { fullMap.append(span); shortMap.append(span) }
                    }
                    continue
                }
                let reading = SearchIndex.reading(scalar)
                guard let first = reading.first else { continue }
                full += reading
                short.append(first)
                if mapping {
                    fullMap.append(contentsOf: repeatElement(span, count: reading.utf16.count))
                    shortMap.append(contentsOf: repeatElement(span, count: first.utf16.count))
                }
            }
        }

        static func accepts(_ key: String) -> Bool {
            (2...64).contains(key.utf8.count) && key.utf8.allSatisfy { (97...122).contains($0) }
        }

        func score(_ key: String) -> Int? {
            guard Self.accepts(key) else { return nil }
            if short.contains(key) { return 4 }
            return full.contains(key) ? 3 : nil
        }

        func ranges(_ key: String, limit: Int) -> [NSRange] {
            guard let score = score(key) else { return [] }
            let value = (score == 4 ? short : full) as NSString
            let map = score == 4 ? shortMap : fullMap
            guard !map.isEmpty else { return [] }
            var hits = [NSRange](), start = 0
            while start < value.length, hits.count < limit {
                let hit = value.range(of: key, options: .literal, range: NSRange(location: start, length: value.length - start))
                guard hit.location != NSNotFound else { break }
                start = NSMaxRange(hit)
                let span = NSUnionRange(map[hit.location], map[start - 1])
                if hits.last != span { hits.append(span) }
            }
            return hits
        }
    }

    // Reuse only single-character readings, never snippets or clipboard entries.
    private static let readings: NSCache<NSNumber, NSString> = {
        let cache = NSCache<NSNumber, NSString>()
        cache.countLimit = 4096
        return cache
    }()

    private static func reading(_ scalar: Unicode.Scalar) -> String {
        let key = NSNumber(value: scalar.value)
        if let cached = readings.object(forKey: key) { return cached as String }
        let latin = String(scalar).applyingTransform(.mandarinToLatin, reverse: false) ?? ""
        let reading = latin.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        readings.setObject(reading as NSString, forKey: key)
        return reading
    }

    func approximate(_ term: String) -> Int? {
        if let score = phonetics.score(term) { return score }
        return Self.nearby(term, in: sample) == nil ? nil : 2
    }

    static func nearby(_ term: String, in sample: String) -> Range<String.Index>? {
        guard (2...64).contains(term.count) else { return nil }
        // Ordered, nearby characters. Don't match scattered letters across paragraphs.
        guard term.count >= 3 || term.unicodeScalars.allSatisfy({ $0.properties.isIdeographic }) else { return nil }
        let needle = Array(term)
        var matched = 0, gaps = 0
        var start = sample.startIndex
        for i in sample.indices {
            let ch = sample[i]
            if ch.isNewline { matched = 0; gaps = 0; continue }
            if ch == needle[matched] {
                if matched == 0 { start = i }
                matched += 1
                if matched == needle.count { return start..<sample.index(after: i) }
            } else if matched > 0 {
                gaps += 1
                if gaps > 3 { start = i; matched = ch == needle[0] ? 1 : 0; gaps = 0 }
            }
        }
        return nil
    }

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
    private var index: [UUID: SearchIndex] = [:]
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
        fresh.refreshExtraSearch()
        clips.insert(fresh, at: 0)
        keys[fresh.id] = key
        index[fresh.id] = SearchIndex(fresh.content)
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
        var nextIndex: [UUID:SearchIndex] = [:]
        for item in items {
            let key = item.identity
            guard nextKeys[item.id] == nil, identities.insert(key).inserted else { return false }
            nextKeys[item.id] = key
            if keys[item.id] == key, let cached = index[item.id] {
                nextIndex[item.id] = cached
            } else {
                nextIndex[item.id] = SearchIndex(item.content)
            }
        }
        clips = items
        for i in clips.indices where clips[i].extraSearch == nil { clips[i].refreshExtraSearch() }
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
        self.index[id] = SearchIndex(item.content)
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
    func search(_ q: String, tab: ShelfTab, kind: Kind? = nil, groups: [ClipGroup] = [], source: String? = nil,
                interval: Range<Date>? = nil, order: (([Clip]) -> [Clip])? = nil) -> [Clip] {
        let terms = q.split(whereSeparator: \.isWhitespace).map(String.init)
        if terms.isEmpty && tab == .history && kind == nil && source == nil && interval == nil {
            return order?(clips) ?? clips
        }
        let folded = terms.map(SearchIndex.fold)
        let groupMatches = terms.map { term in
            Set(groups.lazy.filter { $0.name.localizedCaseInsensitiveContains(term) }.map(\.id))
        }
        var scores = [UUID: Int]()
        let matches = clips.filter { item in
            if let source, item.source != source { return false }
            if let interval, !interval.contains(item.time) { return false }
            if let kind, item.kind != kind { return false }
            if tab == .pinned && item.pinnedAt == nil { return false }
            if tab == .favorites && !item.star { return false }
            if tab == .work && !item.work { return false }
            if case let .group(id) = tab, item.groupIDs?.contains(id) != true { return false }
            guard !terms.isEmpty else { return true }
            let indexed = index[item.id] ?? SearchIndex(item.content)
            var score = 0
            for i in terms.indices {
                let term = terms[i], key = folded[i]
                if indexed.folded == key { score += 12 }
                else if SearchIndex.contains(indexed.folded, term: key) { score += 10 }
                else if [item.memo, item.title, item.linkLabel, item.recognizedText].contains(where: {
                    $0?.localizedCaseInsensitiveContains(term) == true
                }) || item.parts?.contains(where: {
                    $0.url?.localizedCaseInsensitiveContains(term) == true || $0.title?.localizedCaseInsensitiveContains(term) == true
                }) == true { score += 9 }
                else if item.files.contains(where: { $0.path.localizedCaseInsensitiveContains(term) }) { score += 8 }
                else if item.source.localizedCaseInsensitiveContains(term) ||
                    item.groupIDs?.isDisjoint(with: groupMatches[i]) == false ||
                    item.kind.rawValue == term || (item.pinnedAt != nil && term == "置顶") ||
                    (item.star && term == "收藏") || (item.work && term == "工作") ||
                    (item.canPasteRichText && term == "富文本") { score += 6 }
                else if let loose = indexed.approximate(key) ?? item.extraSearch?.approximate(key) { score += loose }
                else { return false }
            }
            scores[item.id] = score
            return true
        }
        let ordered = order?(matches) ?? matches
        // In collections a search filters the user's existing order, including pins and manual ranks.
        guard tab == .history, !terms.isEmpty else { return ordered }
        return ordered.sorted { scores[$0.id, default: 0] > scores[$1.id, default: 0] }
    }
}
