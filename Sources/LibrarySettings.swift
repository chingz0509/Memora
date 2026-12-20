import SwiftUI

struct FirstRecordingSheet: View {
    @ObservedObject var model: Controller
    private typealias Choice = State<StorageScope>
    private typealias Flag = State<Bool>
    @Choice private var scope: StorageScope
    @Flag private var failure = false

    init(model: Controller, scope: StorageScope) {
        self.model = model
        _scope = Choice(wrappedValue: scope)
    }

    private func choiceText(_ choice: StorageScope) -> (title: String, detail: String) {
        switch choice {
        case .session: return ("退出后清空", "只在这次打开 Memora 时可用。")
        case .favorites: return ("保留收藏", "加星的内容下次还能用。")
        case .all:
            let days = model.prefs.days
            return ("保留历史", days == 0 ? "复制过的内容下次仍可找回。" : "未收藏、置顶或分组的记录保留 \(days) 天。")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("退出后保留哪些记录？").font(.title2.weight(.semibold))
            Text("保留的内容会加密存放在这台 Mac。")
                .foregroundStyle(.secondary)
            VStack(spacing: 0) {
                ForEach(StorageScope.allCases) { option in
                    let copy = choiceText(option)
                    Button {
                        scope = option
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: scope == option ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(scope == option ? Color.accentColor : .secondary)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(copy.title).fontWeight(.medium)
                                Text(copy.detail).font(.callout).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 9).padding(.horizontal, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(scope == option ? .isSelected : [])
                    if option != .all { Divider().padding(.leading, 35) }
                }
            }
            .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
            if failure {
                Text("暂时无法加密保存。请重试，或选择「退出后清空」。")
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("取消") { model.firstRecordingPrompt = false }.keyboardShortcut(.cancelAction)
                Button("开启记录") {
                    do { try model.startFirstRecording(scope) }
                    catch { failure = true }
                }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 410)
        .onChange(of: scope) { _ in failure = false }
    }
}

private struct PendingChange: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    let destructive: Bool
    let apply: () -> Void
}

struct StorageControls: View {
    @ObservedObject var model: Controller
    private typealias Pending = State<PendingChange?>
    private typealias Days = State<String>
    @Days private var customDays = ""
    @Pending private var pending: PendingChange?
    private var prefs: Preferences { model.prefs }
    private var history: History { model.history }
    private var mb: Int { prefs.budget / 1_048_576 }
    private var regular: [Clip] { history.clips.filter { !$0.protected } }

    private func size(_ bytes: Int) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        if bytes < 1_048_576 { return String(format: "%.1f KiB", Double(bytes) / 1024) }
        return String(format: "%.1f MiB", Double(bytes) / 1_048_576)
    }

    private func changeScope(_ scope: StorageScope) {
        guard scope != prefs.storage else { return }
        model.poll()
        let review = model.reviewLibrary()
        let warning: String
        if scope == .session {
            warning = "将删除整个本机存档。当前面板的内容仍可用到退出。"
        } else if prefs.storage == .all {
            warning = "将从本机存档移除所有未加星的记录。当前面板的内容仍可用到退出。"
        } else {
            warning = "保存范围包括已有及新内容，可能含有敏感信息。密钥存放在系统钥匙串。"
        }
        pending = PendingChange(title: "切换为「\(scope.rawValue)」？", detail: review.impact(scope) + "\n" + warning + "\n" + scope.hint,
                                destructive: prefs.storage == .all || scope == .session) {
            model.setStorage(scope, reviewed: review)
        }
    }

    private func limits(count: Int? = nil, capacity: Int? = nil, days: Int? = nil) {
        let n = count ?? prefs.limit, m = capacity ?? mb, d = days ?? prefs.days
        var projected = history
        projected.limit = n
        projected.budget = m * 1_048_576
        projected.prune(days: prefs.storage == .all ? d : 0, promoteUsed: prefs.promoteUsed == true)
        let removed = history.clips.count - projected.clips.count
        let before = Dictionary(uniqueKeysWithValues: history.clips.map { ($0.id, $0.time) })
        let apply = {
            guard before == Dictionary(uniqueKeysWithValues: model.history.clips.map({ ($0.id, $0.time) })) else {
                model.capacityWarning = "历史已变化，请重新选择上限"
                return
            }
            model.changeLimits(count: n, mb: m, days: d)
        }
        if removed > 0 && !model.demo {
            pending = PendingChange(title: "调整上限并清理记录？",
                detail: "按当前用量将清理 \(removed) 条普通记录。期间有新复制时会取消调整，收藏、置顶和分组不受影响，清理无法撤销。",
                destructive: true, apply: apply)
        } else { apply() }
    }

    private func clean(_ clips: [Clip]) {
        let ids = Dictionary(uniqueKeysWithValues: clips.map { ($0.id, $0.time) })
        let bytes = clips.reduce(0) { $0 + $1.size }
        pending = PendingChange(title: "清理 \(ids.count) 条普通记录？",
            detail: "可释放约 \(size(bytes))。收藏、置顶、分组和原文件不受影响。此操作无法撤销。", destructive: true) {
            model.cleanConfirmed(ids)
        }
    }

    private var capacity: some View {
        let used = model.demo ? 0 : history.used
        let reserved = model.demo ? 0 : history.protectedBytes
        let count = model.demo ? 0 : history.regularCount
        return SettingsGroup("历史容量") {
            HStack {
                Text("\(count) / \(prefs.limit) 条").font(.headline)
                Spacer()
                Text("\(size(used)) / \(mb) MiB").monospacedDigit()
            }
            ProgressView(value: min(1, Double(used) / Double(prefs.budget)))
                .tint(used * 10 >= prefs.budget * 9 ? .orange : .accentColor)
            Text("置顶与分组 \(size(reserved)) · 普通 \(size(used - reserved)) · 剩余 \(size(max(0, prefs.budget - used)))")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("独立收藏  \(model.demo ? 0 : history.clips.count - count) / \(History.favoriteLimit) 条 · \(size(model.demo ? 0 : history.favoriteBytes)) / \(History.favoriteBudget / 1_048_576) MiB")
                .font(.callout).monospacedDigit()
            Picker("历史条数上限", selection: Binding(get: { prefs.limit }, set: { limits(count: $0) })) {
                ForEach([50,100,200,500], id: \.self) { n in Text("\(n) 条").tag(n) }
            }
            Picker("内容容量上限", selection: Binding(get: { mb }, set: { limits(capacity: $0) })) {
                ForEach([32,64,128,256], id: \.self) { n in Text("\(n) MiB").tag(n) }
            }
            Text("按内容大小估算，含格式与文件路径。达到任一上限时优先移除" +
                 (prefs.promoteUsed == true ? "最久未使用的普通记录。" : "较早复制的普通记录。"))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !model.capacityWarning.isEmpty {
                Text(model.capacityWarning).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Menu("清理普通记录…") {
                ForEach([5,15,30,60,1440], id: \.self) { minutes in
                    let title = minutes < 60 ? "\(minutes) 分钟" : "\(minutes / 60) 小时"
                    Button("最近 " + title + "…") {
                        clean(model.recentRegular(minutes: minutes))
                    }.disabled(model.recentRegular(minutes: minutes).isEmpty)
                }
                Divider()
                Button("全部普通记录（\(regular.count) 条）") { clean(regular) }
                let images = regular.filter { $0.kind == .picture }
                Button("仅图片（\(images.count) 条）") { clean(images) }.disabled(images.isEmpty)
                ForEach([1,7,30], id: \.self) { days in
                    let cutoff = Date().addingTimeInterval(-Double(days) * 86400)
                    let older = regular.filter { ($0.unprotectedAt ?? $0.time) < cutoff }
                    Button("\(days) 天前（\(older.count) 条）") { clean(older) }.disabled(older.isEmpty)
                }
            }.fixedSize().disabled(model.demo || regular.isEmpty)
        }.disabled(model.locked)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            SettingsGroup("本机存储") {
                Picker("保存范围", selection: Binding(get: { prefs.storage }, set: changeScope)) {
                    ForEach(StorageScope.allCases) { scope in
                        Text(scope.rawValue).tag(scope).disabled(model.locked && scope != .session)
                    }
                }
                Text(prefs.storage.hint).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if prefs.storage == .all {
                    Picker("普通记录保留", selection: Binding(get: { prefs.days }, set: { limits(days: $0) })) {
                        Text("不按天清理").tag(0)
                        ForEach([1,7,30], id: \.self) { days in Text("\(days) 天").tag(days) }
                        if ![0,1,7,30].contains(prefs.days) { Text("\(prefs.days) 天").tag(prefs.days) }
                    }.disabled(model.locked)
                    HStack {
                        TextField("自定 1–3650 天", text: $customDays).frame(width: 145)
                        Button("应用天数") {
                            if let d = Int(customDays) { limits(days: d); customDays = "" }
                        }.disabled(!(1...3650).contains(Int(customDays) ?? 0))
                    }.disabled(model.locked)
                    Text("不按天清理仍受容量限制。单条到期时间优先于普通保留天数和保护标记。")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Text("取消最后一个收藏、置顶或分组标记后，保留期从移出时重新计算。")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            capacity
        }
        .alert(item: $pending) { change in
            Alert(title: Text(change.title), message: Text(change.detail),
                  primaryButton: change.destructive ? .destructive(Text("确认"), action: change.apply)
                                                   : .default(Text("确认"), action: change.apply),
                  secondaryButton: .cancel(Text("取消")))
        }
    }
}

struct GroupSettings: View {
    @ObservedObject var model: Controller
    private typealias Name = State<String>
    private typealias Editing = State<UUID?>
    private typealias Removal = State<ClipGroup?>
    @Name private var name = ""
    @Editing private var editing: UUID?
    @Removal private var removal: ClipGroup?

    private func save() {
        guard model.validName(name, except: editing) != nil else { return }
        if let editing { model.renameGroup(editing, to: name) }
        else { model.createGroup(name) }
        name = ""
        editing = nil
    }

    var body: some View {
        SettingsGroup("自定义分组") {
            if model.demo || model.locked {
                Text(model.demo ? "开启记录后可创建分组。" : "请先解锁历史记录。")
            } else {
                HStack {
                    TextField("分组名称", text: $name).onSubmit(save)
                    Button(editing == nil ? "新建" : "保存", action: save)
                        .disabled(model.validName(name, except: editing) == nil)
                    if editing != nil { Button("取消") { editing = nil; name = "" } }
                }
                if !name.isEmpty && model.validName(name, except: editing) == nil {
                    Text("名称需为 1–30 个字符，不能与已有分组重名。").font(.callout).foregroundStyle(.orange)
                }
                ForEach(model.groups) { group in
                    Divider()
                    HStack(spacing: 10) {
                        Text(group.name).lineLimit(1).help(group.name)
                        Text("\(model.history.clips.filter { $0.groupIDs?.contains(group.id) == true }.count)")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button { model.moveGroup(group.id, by: -1) } label: { Image(systemName: "arrow.up") }
                            .disabled(group.id == model.groups.first?.id).help("上移")
                        Button { model.moveGroup(group.id, by: 1) } label: { Image(systemName: "arrow.down") }
                            .disabled(group.id == model.groups.last?.id).help("下移")
                        Button { editing = group.id; name = group.name } label: { Image(systemName: "pencil") }.help("重命名")
                        Button { removal = group } label: { Image(systemName: "trash") }.help("删除分组")
                    }.buttonStyle(.borderless)
                }
                Text("在面板中右键卡片或多选后加入分组。同一条记录可加入多个分组。")
                    .fixedSize(horizontal: false, vertical: true)
                Text(model.prefs.storage.hint).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if !model.capacityWarning.isEmpty { Text(model.capacityWarning).foregroundStyle(.orange) }
            }
        }
        .alert(item: $removal) { group in
            Alert(title: Text("删除「\(group.name)」？"), message: Text("只移除这个分组，原记录仍在历史中。"),
                  primaryButton: .destructive(Text("删除分组")) {
                      model.removeGroup(group.id)
                      if editing == group.id { editing = nil; name = "" }
                  }, secondaryButton: .cancel(Text("取消")))
        }
    }
}
