import SwiftUI

struct MatchNavigator: View {
    let text: String
    let query: String
    private typealias Hits = State<[NSRange]>
    private typealias Position = State<Int>
    @Hits private var hits: [NSRange] = []
    @Position private var position = 0

    static func ranges(_ text: String, _ query: String) -> [NSRange] {
        let value = text as NSString
        var matches = [NSRange]()
        for term in Set(query.split(whereSeparator: \.isWhitespace)) {
            var offset = 0
            while offset < value.length {
                let hit = value.range(of: String(term), options: .caseInsensitive,
                                      range: NSRange(location: offset, length: value.length - offset))
                guard hit.location != NSNotFound, hit.length > 0 else { break }
                matches.append(hit)
                offset = NSMaxRange(hit)
            }
        }
        return matches.sorted { $0.location < $1.location }
    }

    var body: some View {
        VStack(spacing: 4) {
            if !hits.isEmpty {
                HStack {
                    Text("匹配 \(position + 1) / \(hits.count)").monospacedDigit()
                    Spacer()
                    Button { position = (position + hits.count - 1) % hits.count } label: {
                        Image(systemName: "chevron.up")
                    }.help("上一处")
                    Button { position = (position + 1) % hits.count } label: {
                        Image(systemName: "chevron.down")
                    }.help("下一处")
                }.padding(.horizontal, 12).padding(.top, 8)
            }
            MatchView(text: text, hits: hits, position: position)
        }.onAppear { hits = Self.ranges(text, query) }.id(text)
    }
}

private struct MatchView: NSViewRepresentable {
    let text: String
    let hits: [NSRange]
    let position: Int

    final class Coordinator { var selected: NSRange? }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let view = scroll.documentView as! NSTextView
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        scroll.drawsBackground = false
        view.textContainerInset = NSSize(width: 10, height: 10)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView, let storage = view.textStorage else { return }
        let hit = hits.indices.contains(position) ? hits[position] : nil
        guard view.string != text || context.coordinator.selected != hit else { return }
        if view.string != text || context.coordinator.selected == nil {
            let styled = NSMutableAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 16), .foregroundColor: NSColor.labelColor])
            for range in hits.prefix(256) {
                styled.addAttributes([.backgroundColor: NSColor.systemYellow, .foregroundColor: NSColor.black], range: range)
            }
            storage.setAttributedString(styled)
        }
        context.coordinator.selected = hit
        if let hit {
            view.setSelectedRange(hit)
            DispatchQueue.main.async { [weak view] in
                guard view?.selectedRange() == hit else { return }
                view?.scrollRangeToVisible(hit)
            }
        }
    }
}
