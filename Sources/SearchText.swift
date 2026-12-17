import SwiftUI

enum SearchText {
    private static func terms(_ query: String) -> [String] {
        query.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    static func matches(_ value: String, query: String) -> Bool {
        terms(query).contains { value.range(of: $0, options: .caseInsensitive) != nil }
    }

    // Never use offsets from the folded index. Case folding can change the length.
    static func snippet(_ text: String, query: String, context: Int = 14) -> String {
        let first = terms(query).compactMap { text.range(of: $0, options: .caseInsensitive)?.lowerBound }.min()
        guard let first else { return String(text.prefix(400)) }
        let start = text.index(first, offsetBy: -context, limitedBy: text.startIndex) ?? text.startIndex
        let newline = text[start..<first].lastIndex(where: \.isNewline)
        let offset = newline.map { text.index(after: $0) } ?? start
        return (offset == text.startIndex ? "" : "…") + String(text[offset...].prefix(400))
    }

    static func highlight(_ text: String, query: String) -> AttributedString {
        var result = AttributedString(text)
        for term in Set(terms(query)) {
            var from = text.startIndex
            // Bound the number of styled runs for very repetitive full-text previews.
            for _ in 0..<256 {
                guard from < text.endIndex,
                      let hit = text.range(of: term, options: .caseInsensitive, range: from..<text.endIndex),
                      hit.upperBound > from,
                      let range = Range(hit, in: result) else { break }
                result[range].backgroundColor = Color(red: 1, green: 0.85, blue: 0.37)
                result[range].foregroundColor = Color(white: 0.09)
                from = hit.upperBound
            }
        }
        return result
    }

    static func label(_ text: String, query: String) -> Text {
        query.isEmpty ? Text(verbatim: text) : Text(highlight(text, query: query))
    }
}
