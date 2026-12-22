import Foundation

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

    struct Query {
        let folded: String
        let symbols: [UInt32]
        let roman: Bool

        init(_ text: String) {
            folded = SearchIndex.fold(text)
            let scalars = folded.unicodeScalars
            let hasLatin = scalars.contains { (97...122).contains($0.value) }
            roman = hasLatin && scalars.allSatisfy { (97...122).contains($0.value) }
            if hasLatin && (2...64).contains(scalars.count)
                && scalars.allSatisfy({ (97...122).contains($0.value) || $0.properties.isIdeographic }) {
                symbols = scalars.map { $0.value }
            } else { symbols = [] }
        }
    }

    // Only visible text needs original UTF-16 offsets. Never map from case-folded text.
    struct Phonetics {
        private struct Unit {
            let character: UInt32
            let start: Int
            let length: Int
        }
        private var units = [Unit]()
        private var letters = [UInt8]()
        private var initials = ""
        private var spans = [NSRange]()

        // Longest phrase wins. The same syllables drive ranking and UTF-16 highlights.
        private static let phrases: [Character: [([Character], [String])]] = {
            let readings = [
                "重庆": "chong qing", "重复": "chong fu", "重新": "chong xin", "重启": "chong qi",
                "重试": "chong shi", "重构": "chong gou", "重置": "chong zhi", "重要": "zhong yao",
                "重量": "zhong liang", "银行": "yin hang", "行业": "hang ye", "行情": "hang qing",
                "行李": "xing li", "行动": "xing dong", "执行": "zhi xing", "运行": "yun xing",
                "旅行": "lu xing", "行程": "xing cheng", "行长": "hang zhang", "银行行长": "yin hang hang zhang",
                "长安": "chang an", "长沙": "chang sha", "长春": "chang chun", "长城": "chang cheng",
                "长江": "chang jiang", "长度": "chang du", "长期": "chang qi", "成长": "cheng zhang",
                "长大": "zhang da", "校长": "xiao zhang", "家长": "jia zhang", "增长": "zeng zhang",
                "音乐": "yin yue", "乐器": "yue qi", "乐队": "yue dui", "快乐": "kuai le",
                "朝阳": "chao yang", "厦门": "xia men", "单价": "dan jia", "单县": "shan xian",
                "还款": "huan kuan", "归还": "gui huan", "调研": "diao yan", "调整": "tiao zheng",
                "调查": "diao cha", "角色": "jue se", "了解": "liao jie", "处理": "chu li",
                "会计": "kuai ji", "便宜": "pian yi", "数据": "shu ju", "数码": "shu ma"
            ]
            var grouped = [Character: [([Character], [String])]]()
            for (word, value) in readings.sorted(by: { $0.key.count > $1.key.count }) {
                grouped[word.first!, default: []].append((Array(word), value.components(separatedBy: " ")))
            }
            return grouped
        }()

        init(_ value: String, mapping: Bool = false) {
            guard value.unicodeScalars.contains(where: { $0.properties.isIdeographic }) else { return }
            var offset = 0
            let characters = Array(value)
            var phrase = [String](), end = 0
            for (i, character) in characters.enumerated() {
                let length = character.utf16.count
                defer { offset += length }
                guard let scalar = character.unicodeScalars.first, scalar.properties.isIdeographic else {
                    if units.last?.length != 0, !units.isEmpty {
                        units.append(Unit(character: 0, start: letters.count, length: 0))
                        letters.append(32)
                        initials.append(" ")
                        if mapping { spans.append(NSRange(location: offset, length: length)) }
                    }
                    continue
                }
                if i >= end, let match = Self.phrases[character]?.first(where: { characters[i...].starts(with: $0.0) }) {
                    phrase = match.1
                    end = i + phrase.count
                }
                let reading = i < end ? phrase[phrase.count - (end - i)] : SearchIndex.reading(scalar)
                guard let first = reading.first else { continue }
                units.append(Unit(character: scalar.value, start: letters.count, length: reading.utf8.count))
                letters += reading.utf8
                initials.append(first)
                if mapping { spans.append(NSRange(location: offset, length: length)) }
            }
        }

        // Each Han character can consume itself, its initial or its whole syllable.
        // One bit per reachable query position keeps ambiguous readings bounded.
        private func end(of needle: [UInt32], from start: Int) -> Int? {
            var positions: UInt64 = 1
            for i in start..<units.count {
                let unit = units[i]
                guard unit.length != 0 else { break }
                var next: UInt64 = 0
                while positions != 0 {
                    let j = positions.trailingZeroBitCount
                    positions &= positions - 1
                    let literal = needle[j] == unit.character
                    guard literal || needle[j] == letters[unit.start] else { continue }
                    if j + 1 == needle.count { return i }
                    next |= 1 << (j + 1)
                    guard !literal, unit.length > 1, j + unit.length <= needle.count else { continue }
                    var k = 1
                    while k < unit.length, needle[j+k] == letters[unit.start+k] { k += 1 }
                    if k == unit.length {
                        if j + k == needle.count { return i }
                        next |= 1 << (j + k)
                    }
                }
                if next == 0 { break }
                positions = next
            }
            return nil
        }

        func resolve(_ query: Query, limit: Int = 0) -> (score: Int, hits: [NSRange]) {
            guard let first = query.symbols.first, !units.isEmpty else { return (0, []) }
            if first < 128 && !initials.utf8.contains(UInt8(first)) {
                return partial(query, limit: limit)
            }
            var hits = [NSRange]()
            var best = 0, start = 0
            while start < units.count {
                let unit = units[start]
                guard unit.length > 0, unit.character == first || letters[unit.start] == first,
                      let last = end(of: query.symbols, from: start) else {
                    start += 1
                    continue
                }
                let score = query.roman && last - start + 1 == query.symbols.count ? 4 : 5
                if score > best { best = score; hits.removeAll(keepingCapacity: true) }
                if score == best, !spans.isEmpty, hits.count < limit {
                    hits.append(NSUnionRange(spans[start], spans[last]))
                }
                if best == 5 && hits.count >= limit { break }
                start = last + 1
            }
            return best == 0 ? partial(query, limit: limit) : (best, hits)
        }

        // Preserve partial pinyin while typing, below full syllables and initials.
        private func partial(_ query: Query, limit: Int) -> (Int, [NSRange]) {
            guard query.roman, query.symbols.count >= 2 else { return (0, []) }
            let key = Array(query.folded.utf8)
            return letters.withUnsafeBytes { bytes in
                key.withUnsafeBytes { needle in
                    guard let base = bytes.baseAddress, let start = needle.baseAddress,
                          let ptr = memmem(base, bytes.count, start, needle.count) else { return (0, []) }
                    let pos = base.distance(to: ptr)
                    guard limit > 0, !spans.isEmpty,
                          let first = units.firstIndex(where: { $0.start + $0.length > pos }),
                          let last = units.firstIndex(where: { $0.start + $0.length >= pos + key.count }) else { return (3, []) }
                    return (3, [NSUnionRange(spans[first], spans[last])])
                }
            }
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

    func approximate(_ query: Query) -> Int {
        let score = phonetics.resolve(query).score
        if score > 0 { return score }
        return Self.nearby(query.folded, in: sample) == nil ? 0 : 2
    }

    static func nearby(_ term: String, in sample: String) -> Range<String.Index>? {
        guard (2...64).contains(term.count) else { return nil }
        // Ordered, nearby characters. Don't match scattered letters across paragraphs.
        guard term.count >= 3 || term.unicodeScalars.allSatisfy({ $0.properties.isIdeographic }) else { return nil }
        if let first = term.utf8.first, first < 128, !sample.utf8.contains(first) { return nil }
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
