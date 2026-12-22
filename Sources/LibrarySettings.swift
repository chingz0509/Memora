import SwiftUI
import ServiceManagement

struct FirstRecordingSheet: View {
    @ObservedObject var model: Controller
    private typealias Choice = State<StorageScope>
    private typealias Flag = State<Bool>
    @Choice private var scope: StorageScope = .all
    @Flag private var failure = false
    @Flag private var resume: Bool
    @Flag private var direct: Bool
    @Flag private var login = false

    init(model: Controller) {
        self.model = model
        _scope = Choice(initialValue: model.prefs.storage)
        _resume = Flag(initialValue: model.prefs.resume != false)
        _direct = Flag(initialValue: model.prefs.directPaste)
    }

    private func choiceDetail(_ choice: StorageScope) -> String {
        switch choice {
        case .session: return choice.hint
        case .favorites: return "下次打开时，只有收藏的记录还在。"
        case .all: return model.prefs.regularRetention
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("保存剪贴板历史").font(.title2.weight(.semibold))
            VStack(spacing: 0) {
                ForEach(StorageScope.allCases) { option in
                    Button {
                        scope = option
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: scope == option ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(scope == option ? Color.accentColor : .secondary)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(option.rawValue).fontWeight(.medium)
                                Text(choiceDetail(option)).font(.callout).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 9).padding(.horizontal, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(scope == option ? .isSelected : [])
                    if option != .session { Divider().padding(.leading, 35) }
                }
            }
            .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
            Toggle("下次启动时自动记录", isOn: $resume)
            Toggle("按回车或双击直接粘贴", isOn: $direct)
            if direct {
                Text("首次直接粘贴需要辅助功能权限，也可以选择「这次仅复制」。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            #if !PREVIEW && !LAUNCH_TESTS
            if SMAppService.mainApp.status != .enabled {
                Toggle("登录 Mac 时启动 Memora", isOn: $login)
            }
            #endif
            if failure {
                Text("暂时无法保存到这台 Mac。请检查钥匙串和磁盘，再试一次。")
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("取消") { model.firstRecordingPrompt = false }.keyboardShortcut(.cancelAction)
                Button("开启记录") {
                    do {
                        try model.startFirstRecording(scope, resume: resume, direct: direct)
                        #if !PREVIEW && !LAUNCH_TESTS
                        if login {
                            do {
                                try SMAppService.mainApp.register()
                                if SMAppService.mainApp.status == .requiresApproval { model.note = "请在系统设置中批准登录项。" }
                            } catch { model.note = "添加登录项失败，请在通用设置中重试。" }
                        }
                        #endif
                    }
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
    let changeScope: (StorageScope) -> Void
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

    private func limits(count: Int? = nil, capacity: Int? = nil, days: Int? = nil) {
        let limits = HistoryLimits(count: count ?? prefs.limit, capacityMiB: capacity ?? mb, days: days ?? prefs.days)
        guard let plan = model.planLimits(limits) else { return }
        if plan.records.isEmpty {
            model.applyCleanup(plan)
        } else {
            pending = PendingChange(title: "调整上限并清理记录？",
                detail: "将清理 \(plan.records.count) 条记录。若记录或设置发生变化，需要重新确认。此操作无法撤销。",
                destructive: true) { model.applyCleanup(plan) }
        }
    }

    private func clean(_ clips: [Clip]) {
        let plan = model.planCleanup(clips)
        guard !plan.records.isEmpty else { return }
        pending = PendingChange(title: "清理 \(plan.records.count) 条普通记录？",
            detail: "可释放约 \(size(plan.bytes))。收藏、置顶、分组和原文件不受影响。此操作无法撤销。", destructive: true) {
            model.applyCleanup(plan)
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
            SettingsGroup("保存方式") {
                Picker("保留内容", selection: Binding(get: { model.demo ? .all : prefs.storage }, set: changeScope)) {
                    ForEach(StorageScope.allCases) { scope in
                        Text(scope.rawValue).tag(scope)
                    }
                }.disabled(model.locked || model.demo)
                Text(prefs.storage == .all ? prefs.regularRetention : prefs.storage.hint)
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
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
                    Text("单条到期时间优先于普通保留天数和保护标记。")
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
