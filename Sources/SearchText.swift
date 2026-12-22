import SwiftUI

enum SearchText {
    // Rank with the cached index, then resolve ranges only for the displayed text.
    static func ranges(_ text: String, query: String, perTerm: Int = .max, excerpt: Bool = false) -> [NSRange] {
        guard !query.isEmpty, !text.isEmpty else { return [] }
        let value = text as NSString
        var matches = [NSRange]()
        lazy var sample = String(text.prefix(SearchIndex.sampleLimit))
        lazy var phonetics = SearchIndex.Phonetics(sample, mapping: true)
        for term in Set(query.split(whereSeparator: \.isWhitespace).map(String.init)) {
            var offset = 0, count = 0
            while offset < value.length, count < perTerm {
                let hit = value.range(of: term, options: .caseInsensitive,
                                      range: NSRange(location: offset, length: value.length - offset))
                guard hit.location != NSNotFound, hit.length > 0 else { break }
                matches.append(hit)
                offset = NSMaxRange(hit)
                count += 1
            }
            guard count == 0 else { continue }
            let token = SearchIndex.Query(term)
            let key = token.folded
            if !token.symbols.isEmpty {
                // Short initials can also match adjacent words. Keep cards focused on the first hit.
                let hits = phonetics.resolve(token, limit: excerpt ? 1 : perTerm).hits
                if !hits.isEmpty {
                    matches += hits
                    continue
                }
            }
            // Do not transfer indices from a case fold that expands a character.
            guard (2...64).contains(key.count) else { continue }
            let folded = SearchIndex.fold(sample)
            if let span = SearchIndex.nearby(key, in: folded), folded.count == sample.count {
                let start = sample.index(sample.startIndex, offsetBy: folded.distance(from: folded.startIndex, to: span.lowerBound))
                let end = sample.index(start, offsetBy: folded.distance(from: span.lowerBound, to: span.upperBound))
                matches.append(NSRange(start..<end, in: sample))
            }
        }
        return matches.sorted { $0.location < $1.location }
    }

    static func matches(_ value: String, query: String) -> Bool {
        !ranges(value, query: query, perTerm: 1).isEmpty
    }

    static func snippet(_ text: String, query: String, context: Int = 6) -> String {
        guard let hit = ranges(text, query: query, perTerm: 1).first,
              let first = Range(hit, in: text)?.lowerBound else { return String(text.prefix(400)) }
        let start = text.index(first, offsetBy: -context, limitedBy: text.startIndex) ?? text.startIndex
        let newline = text[start..<first].lastIndex(where: \.isNewline)
        let offset = newline.map { text.index(after: $0) } ?? start
        return (offset == text.startIndex ? "" : "…") + String(text[offset...].prefix(400))
    }

    static func highlight(_ text: String, query: String) -> AttributedString {
        var result = AttributedString(text)
        for hit in ranges(text, query: query, perTerm: 256, excerpt: true).prefix(256) {
            guard let span = Range(hit, in: text), let range = Range(span, in: result) else { continue }
            result[range].backgroundColor = Color(red: 1, green: 0.85, blue: 0.37)
            result[range].foregroundColor = Color(white: 0.09)
        }
        return result
    }

    static func label(_ text: String, query: String) -> Text {
        query.isEmpty ? Text(verbatim: text) : Text(highlight(text, query: query))
    }
}
