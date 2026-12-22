import SwiftUI

enum DayFilter: Equatable {
    case all, today, yesterday, week, month, custom(Date, Date)

    var title: String {
        switch self {
        case .all: return "全部日期"
        case .today: return "今天"
        case .yesterday: return "昨天"
        case .week: return "近 7 天"
        case .month: return "近 30 天"
        case .custom: return "自定日期"
        }
    }

    func interval(now: Date = Date(), calendar: Calendar = .current) -> Range<Date>? {
        let today = calendar.startOfDay(for: now)
        func shift(_ date: Date, _ days: Int) -> Date {
            calendar.date(byAdding: .day, value: days, to: date) ?? date
        }
        switch self {
        case .all: return nil
        case .today: return today..<shift(today, 1)
        case .yesterday: return shift(today, -1)..<today
        case .week: return shift(today, -6)..<shift(today, 1)
        case .month: return shift(today, -29)..<shift(today, 1)
        case .custom(let a, let b):
            return calendar.startOfDay(for: min(a,b))..<shift(calendar.startOfDay(for: max(a,b)), 1)
        }
    }
}

enum FavoriteSort: String, CaseIterable {
    case recent = "最近复制", added = "最近收藏", oldest = "最早复制", manual = "手动排序"
}

// Keep the original field intact for editing. Quoted input searches literal date words.
struct SearchIntent {
    var text: String
    var date: String?
    var kind: Kind?
    var screenshotsOnly = false

    init(_ raw: String) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        text = value
        if value.count > 1, value.first == "\"", value.last == "\"" {
            text = String(value.dropFirst().dropLast())
            return
        }
        let dates = ["今天","今日","昨天","昨日","前天","本周","这周","上周","本月","这个月","上个月","上月",
                     "近7天","最近7天","最近一周","近30天","最近30天","最近三天","最近3天","近3天"]
        let types: [String: Kind] = ["截图": .picture, "图片": .picture, "照片": .picture, "文本": .text,
                                     "文字": .text, "文件": .files, "链接": .link, "颜色": .color]
        guard let token = dates.first(where: { value.hasPrefix($0) }) else { return }
        let tail = value.dropFirst(token.count)
        let connectors = ["复制的", "保存的", "收录的", "的"]
        guard tail.isEmpty || tail.first?.isWhitespace == true ||
                connectors.contains(where: { tail.hasPrefix($0) }) || types.keys.contains(where: { tail.hasPrefix($0) }) else { return }
        date = token
        var rest = tail.trimmingCharacters(in: .whitespaces)
        if let connector = connectors.first(where: { rest.hasPrefix($0) }) { rest.removeFirst(connector.count) }
        var terms = rest.split(whereSeparator: \.isWhitespace).map(String.init)
        if let first = terms.first, let type = types[first] {
            kind = type
            screenshotsOnly = first == "截图"
            terms.removeFirst()
        } else if let last = terms.last, let type = types[last] {
            kind = type
            screenshotsOnly = last == "截图"
            terms.removeLast()
        }
        text = terms.joined(separator: " ")
    }

    func interval(now: Date = Date(), calendar: Calendar = .current) -> Range<Date>? {
        guard let date else { return nil }
        let today = calendar.startOfDay(for: now)
        func shift(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today) ?? today }
        switch date {
        case "今天", "今日": return today..<shift(1)
        case "昨天", "昨日": return shift(-1)..<today
        case "前天": return shift(-2)..<shift(-1)
        case "本周", "这周", "上周":
            let monday = -((calendar.component(.weekday, from: today) + 5) % 7)
            return date == "上周" ? shift(monday - 7)..<shift(monday) : shift(monday)..<shift(1)
        case "本月", "这个月", "上个月", "上月":
            let start = shift(1 - calendar.component(.day, from: today))
            if date == "本月" || date == "这个月" { return start..<shift(1) }
            return (calendar.date(byAdding: .month, value: -1, to: start) ?? start)..<start
        case "最近3天", "近3天", "最近三天": return shift(-2)..<shift(1)
        case "最近30天", "近30天": return shift(-29)..<shift(1)
        default: return shift(-6)..<shift(1)
        }
    }
}

struct ResultKey: Equatable {
    let query: String
    let tab: ShelfTab
    let kind: Kind?
    let source: String?
    let interval: Range<Date>?
    let sort: FavoriteSort
    let promote: Bool
}

@MainActor extension Controller {
    var hasFilters: Bool { kind != nil || sourceFilter != nil || dateFilter != .all }

    func resetFilters() {
        sourceFilter = nil
        dateFilter = .all
        kind = nil
    }

    var sources: [String] {
        var names = Set(history.clips.map(\.source))
        if let sourceFilter { names.insert(sourceFilter) }
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var favoriteSort: FavoriteSort {
        get { prefs.favoriteSort.flatMap(FavoriteSort.init(rawValue:)) ?? .recent }
        set {
            let previous = selected?.id
            prefs.favoriteSort = newValue.rawValue
            refreshResults(keeping: previous)
        }
    }

    func filteredCards() -> [Clip] {
        let sort = tab == .favorites ? favoriteSort : .recent
        if let type = searchIntent.kind, let kind, type != kind { return [] }
        let now = Date()
        var interval = dateFilter.interval(now: now)
        if let dates = searchIntent.interval(now: now) {
            interval = interval?.clamped(to: dates) ?? dates
        }
        let key = ResultKey(query: query, tab: tab, kind: kind ?? searchIntent.kind, source: sourceFilter, interval: interval, sort: sort, promote: prefs.promoteUsed == true)
        if let cached = resultCache, cached.key == key { return cached.items }
        let results = history.search(matchQuery, tab: tab, kind: key.kind, groups: groups, source: sourceFilter,
                                     interval: key.interval, screenshotsOnly: searchIntent.screenshotsOnly) {
            self.sortedCards($0, sort: sort)
        }
        resultCache = (key, results)
        return results
    }

    private func sortedCards(_ items: [Clip], sort: FavoriteSort) -> [Clip] {
        let promote = prefs.promoteUsed == true && tab != .favorites
        if tab == .history {
            guard promote else { return items }
            let searching = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            return items.sorted { a,b in
                if searching, a.sessionUses != b.sessionUses { return a.sessionUses > b.sessionUses }
                return (a.usedAt ?? a.time) > (b.usedAt ?? b.time)
            }
        }
        if !promote && sort == .recent && !items.contains(where: { $0.pinnedAt != nil }) { return items }
        return items.sorted { a,b in
            if (a.pinnedAt != nil) != (b.pinnedAt != nil) { return a.pinnedAt != nil }
            switch sort {
            case .recent:
                let left = a.pinnedAt ?? (promote ? a.usedAt : nil) ?? a.time
                let right = b.pinnedAt ?? (promote ? b.usedAt : nil) ?? b.time
                return left > right
            case .added: return (a.favoriteAt ?? a.time) > (b.favoriteAt ?? b.time)
            case .oldest: return a.time < b.time
            case .manual: return (a.favoriteRank ?? Int.max) < (b.favoriteRank ?? Int.max)
            }
        }
    }

    func moveFavorite(_ clip: Clip, offset: Int) {
        guard !demo, !locked, tab == .favorites else { return }
        let items = visible
        guard let i = items.firstIndex(where: { $0.id == clip.id }), items.indices.contains(i + offset),
              (items[i].pinnedAt == nil) == (items[i + offset].pinnedAt == nil) else {
            note = "只能在置顶区或普通区内移动"
            return
        }
        moveFavorite(clip, to: items[i + offset].id)
    }

    func moveFavorite(_ clip: Clip, to target: UUID) {
        guard canArrange, tab == .favorites, clip.id != target else { return }
        var ordered = sortedCards(history.clips.filter(\.star), sort: favoriteSort)
        guard let i = ordered.firstIndex(where: { $0.id == clip.id && !$0.expired }),
              let j = ordered.firstIndex(where: { $0.id == target && !$0.expired }) else { return }
        guard (ordered[i].pinnedAt == nil) == (ordered[j].pinnedAt == nil) else {
            note = "只能在置顶区或普通区内移动"
            return
        }
        let moved = ordered.remove(at: i)
        ordered.insert(moved, at: j)
        let rank = Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($1.id, $0) })
        var clips = history.clips
        for j in clips.indices where clips[j].star { clips[j].favoriteRank = rank[clips[j].id] }
        history.clips = clips
        favoriteSort = .manual
        refreshResults(keeping: clip.id)
        persistHistory()
    }

    func togglePin(_ clip: Clip) {
        guard !demo, !locked, let i = history.clips.firstIndex(where: { $0.id == clip.id }) else { return }
        var item = history.clips[i]
        item.pinnedAt = item.pinnedAt == nil ? Date() : nil
        if !item.protected {
            guard history.used <= history.budget, history.regularCount <= history.limit else {
                note = "取消置顶会导致记录被清理，请先提高上限"
                return
            }
            item.unprotectedAt = Date()
        } else { item.unprotectedAt = nil }
        history.clips[i] = item
        refreshResults(keeping: item.id)
        persistHistory()
        note = item.pinnedAt == nil ? "已取消置顶" : "已置顶" + storageOutcome(for: [item])
    }

    @discardableResult func saveMemo(_ id: UUID, input: String) -> Bool {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !demo, !locked, text.count <= 200, text.utf8.count <= 4096,
              let i = history.clips.firstIndex(where: { $0.id == id }) else { return false }
        var item = history.clips[i]
        item.memo = text.isEmpty ? nil : text
        guard history.fitsChange(from: history.clips[i], to: item) else { return false }
        let previous = selected?.id
        history.clips[i] = item
        refreshResults(keeping: previous)
        persistHistory()
        return true
    }

    func findReplacement(_ clip: Clip, at position: Int) {
        guard !demo, !locked, panel.attachedSheet == nil, clip.files.indices.contains(position) else { return }
        let old = clip.files[position]
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.allowsMultipleSelection = false
        picker.message = "为「\(old.lastPathComponent)」选择新位置，只更新记录中的路径。"
        picker.beginSheetModal(for: panel) { [weak self] response in
            guard let self, response == .OK, let url = picker.url, !self.locked else { return }
            let previous = self.selected?.id
            guard self.history.relocate(clip.id, index: position, old: old, new: url) else {
                self.note = "无法更新，请检查文件是否存在、重复或超出容量"
                return
            }
            self.refreshResults(keeping: previous)
            self.persistHistory()
            self.note = "已更新文件路径"
        }
    }
}

struct MemoSheet: View {
    @ObservedObject var model: Controller
    let clip: Clip
    private typealias Input = State<String>
    @Input private var text = ""
    @Input private var error = ""
    @FocusState private var focused: Bool
    private func save() {
        guard model.memoTarget?.id == clip.id else { return }
        if model.saveMemo(clip.id, input: text) { model.memoTarget = nil }
        else { error = "记录已移除、容量不足或备注过长。" }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("记录备注").font(.headline)
            TextField("可用于搜索，不随原内容复制", text: $text)
                .focused($focused).onSubmit(save)
            Text("\(text.count) / 200 · 备注与原记录一起保存和清理").font(.callout).foregroundStyle(.secondary)
            if !error.isEmpty { Text(error).foregroundStyle(.orange) }
            HStack {
                Button("清除") { text = "" }
                Spacer()
                Button("取消") { model.memoTarget = nil }.keyboardShortcut(.cancelAction)
                Button("保存", action: save).disabled(text.count > 200).keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(width: 385).onAppear { text = clip.memo ?? ""; focused = true }
    }
}

struct DayRangeSheet: View {
    @ObservedObject var model: Controller
    private typealias Day = State<Date>
    @Day private var start = Date()
    @Day private var end = Date()
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("按复制日期筛选").font(.headline)
            DatePicker("开始", selection: $start, displayedComponents: .date)
            DatePicker("结束", selection: $end, displayedComponents: .date)
            HStack {
                Spacer()
                Button("取消") { model.datePickerOpen = false }.keyboardShortcut(.cancelAction)
                Button("应用") {
                    model.dateFilter = .custom(start, end)
                    model.datePickerOpen = false
                }.disabled(Calendar.current.startOfDay(for: start) > Calendar.current.startOfDay(for: end))
                    .keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width: 300).onAppear {
            if case let .custom(a,b) = model.dateFilter { start = a; end = b }
        }
    }
}
