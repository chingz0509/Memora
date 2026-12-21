import SwiftUI
import ServiceManagement

struct SettingsGroup<Content: View>: View {
    var title: String
    var content: Content
    init(_ title: String = "", @ViewBuilder _ content: () -> Content) {
        self.title = title
        self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if !title.isEmpty { Text(title).font(.headline).padding(.leading, 2) }
            VStack(alignment: .leading, spacing: 12) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(15)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)))
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: Controller
    private typealias FlagState = State<Bool>
    private typealias NoteState = State<String>
    private typealias ClipboardRevisionState = State<Int?>
    private typealias StorageChangeState = State<StorageScopeChange?>
    private var page: Int { model.settingsPage }
    @FlagState private var confirmClear = false
    @ClipboardRevisionState private var clipboardRevision: Int?
    @FlagState private var login = false
    @NoteState private var loginNote = ""
    @StorageChangeState private var storageChange: StorageScopeChange?
    private var version: String { AppVersion.current.version }
    private let sections = ["通用", "历史记录", "隐私", "关于", "分组"]
    private let symbols = ["gearshape", "clock.arrow.circlepath", "hand.raised", "info.circle", "folder"]

    private func refresh() {
        #if !PREVIEW
        login = SMAppService.mainApp.status == .enabled
        if login { loginNote = "" }
        if SMAppService.mainApp.status == .requiresApproval {
            loginNote = "请在系统设置的「登录项」中批准 Memora。"
        }
        #endif
    }
    private func setLogin(_ value: Bool) {
        loginNote = ""
        do {
            if value { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            loginNote = "未能更改登录项。请将 Memora 移到「应用程序」后重试。"
        }
        refresh()
    }
    private var general: some View {
        Group {
            SettingsGroup("粘贴") {
                Toggle("回车、双击或 ⌘1–9 直接粘贴", isOn: Binding(get: { model.prefs.directPaste }, set: { model.prefs.paste = $0 }))
                Text(model.prefs.directPaste ? "直接粘贴需要系统授权。也可按 ⌘C 仅复制。" : "选择记录后按 ⌘V 手动粘贴。")
                    .font(.callout).foregroundStyle(.secondary)
                Picker("文字格式", selection: Binding(get: { model.prefs.plainByDefault == true },
                                                     set: { model.prefs.plainByDefault = $0 })) {
                    Text("保留原格式").tag(false)
                    Text("仅纯文本").tag(true)
                }
            }
            SettingsGroup("快捷键") {
                ShortcutControls(model: model)
            }
            SettingsGroup("启动") {
                Toggle("启动时不显示面板", isOn: Binding(get: { model.prefs.silentLaunch == true }, set: { model.prefs.silentLaunch = $0 }))
                Toggle("启动时自动记录", isOn: Binding(get: { model.prefs.shouldResume }, set: {
                    model.prefs.resume = $0
                    model.prefs.manuallyPaused = nil
                }))
                LabeledContent("登录 Mac 时启动") { Toggle("", isOn: Binding(get: { login }, set: setLogin)).labelsHidden() }
                if !loginNote.isEmpty {
                    Text(loginNote).font(.callout).foregroundStyle(.orange)
                    Button("查看登录项") { SMAppService.openSystemSettingsLoginItems() }
                }
            }
            systemScreenshots
            SettingsGroup("记录顺序") {
                Toggle("使用历史记录后移到前面", isOn: Binding(
                    get: { model.prefs.promoteUsed == true }, set: { model.prefs.promoteUsed = $0 }))
                Text("开启后，容量不足时优先清理最久未使用的普通记录。复制时间、到期时间和收藏排序不变。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private func requestStorageChange(_ scope: StorageScope) {
        storageChange = model.planStorageChange(to: scope)
    }

    private var history: some View {
        Group {
            if !model.storageMessage.isEmpty {
                SettingsGroup {
                    Text(model.storageMessage).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    if model.locked {
                        Button("解锁加密历史", action: model.retryArchiveAccess)
                    } else if model.saveFailed {
                        Button("重新保存") { model.persistHistory() }
                    }
                }
            }
            StorageControls(model: model, changeScope: requestStorageChange)
            BackupControls(model: model)
            SettingsGroup {
                Button("清空全部记录…", role: .destructive) { model.prepareClear(); confirmClear = true }
                    .disabled(model.demo || (model.history.clips.isEmpty && model.groups.isEmpty && model.draft == nil && model.undoBatch == nil && !model.locked))
                Button("清空系统剪贴板…", role: .destructive) {
                    clipboardRevision = model.pasteboard.changeCount
                }.disabled(model.demo)
            }
        }
    }
    private var privacy: some View {
        Group {
            SettingsGroup("暂停与恢复") {
                HStack {
                    Button(model.locked ? "解锁历史…" : model.recording ? "暂停记录" : "继续记录") { model.record() }.disabled(model.demo)
                    if model.recording || model.pauseHint != nil {
                        Menu(model.pauseHint ?? "定时暂停") { PauseOptions(model: model) }.fixedSize()
                    }
                }
                if model.recording { CustomPause(model: model) }
            }
            CaptureTypes(model: model)
            SettingsGroup("隐私保护") {
                Toggle("打开历史或设置时验证身份", isOn: Binding(get: { model.prefs.appLock == true }, set: model.setAppLock))
                    .disabled(model.authContext != nil)
                if model.prefs.appLock == true { Button("立即锁定", action: model.lockNow) }
                Toggle("尝试跳过密码和验证码", isOn: Binding(get: { model.prefs.filterSensitive == true }, set: { model.prefs.filterSensitive = $0 }))
                Text("仅检查复制的文字，可能漏判。复制敏感内容前建议先暂停记录。").font(.callout).foregroundStyle(.secondary)
                Picker("自动清空系统剪贴板", selection: Binding(get: { model.prefs.autoClearSeconds ?? 0 }, set: {
                    model.cancelAutoClear()
                    model.prefs.autoClearSeconds = $0
                })) {
                    Text("关闭").tag(0)
                    Text("30 秒").tag(30)
                    Text("1 分钟").tag(60)
                    Text("5 分钟").tag(300)
                }
            }.disabled(model.demo)
            SettingsGroup("不记录这些应用") {
                ForEach(model.prefs.excluded.keys.sorted(), id: \.self) { id in
                    HStack {
                        Text(model.prefs.excluded[id] ?? id).help(id)
                        Spacer()
                        Button("移除") { model.prefs.excluded.removeValue(forKey: id) }
                    }
                }
                Button("添加应用…") { model.pickExcluded() }
                Text("只影响之后复制的内容。")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }
    private var systemScreenshots: some View {
        SettingsGroup("系统截图") {
            Toggle("自动收录系统截图", isOn: Binding(
                get: { model.prefs.collectScreenshots == true },
                set: { model.prefs.collectScreenshots = $0; model.refreshSystemShots() }
            )).disabled(model.demo)
            Text(model.demo ? "先在面板上开启记录，再选择是否收录系统截图。" :
                    "只在记录期间收录新保存的系统截图，自动识别文字。保留原文件，不改变剪贴板。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if model.prefs.collectScreenshots == true {
                HStack {
                    let folder = model.screenshotFolder ?? model.systemShotDirectory
                    Label(folder.path(percentEncoded: false), systemImage: "folder")
                        .lineLimit(1).truncationMode(.middle).help(folder.path)
                    Spacer()
                    Button("选择…", action: model.pickScreenshotDirectory)
                    if model.prefs.screenshotDirectory != nil {
                        Button("跟随系统") {
                            model.prefs.screenshotDirectory = nil
                            model.refreshSystemShots(restart: true)
                        }
                    }
                }
                if !model.screenshotWarning.isEmpty {
                    Text(model.screenshotWarning).font(.callout).foregroundStyle(.orange)
                    Button("重试") { model.refreshSystemShots(restart: true) }
                } else if !model.recording {
                    Text("已暂停，继续记录后生效。").font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                MemoraWordmark().padding(.leading, 8).padding(.bottom, 22)
                ForEach(sections.indices, id: \.self) { i in
                    Button { model.settingsPage = i } label: {
                        HStack(spacing: 10) {
                            Image(systemName: symbols[i]).frame(width: 20)
                            Text(sections[i])
                        }.padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                            .foregroundStyle(i == page ? Color.white : .primary)
                            .background(i == page ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 8))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Spacer()
                Text("版本 \(version)  ·  测试版").font(.caption).foregroundStyle(.secondary).padding(.leading, 10)
            }.padding(.horizontal, 14).padding(.vertical, 24).frame(width: 178).background(.thinMaterial)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(sections[page]).font(.title2.bold()).padding(.top, 22).padding(.horizontal, 22)
                ScrollView {
                    VStack(alignment: .leading, spacing: 19) {
                    switch page {
                    case 0: general
                    case 1: history
                    case 2: privacy
                    case 4: GroupSettings(model: model)
                    default:
                        UpdateSettings(checker: model.updates)
                    }
                    }.padding(20)
                }.id(page).toggleStyle(.switch).pickerStyle(.menu)
                    .alert(item: $storageChange) { change in
                        let apply = { model.setStorage(change.target, reviewed: change.review) }
                        return Alert(title: Text(change.title), message: Text(change.message),
                                     primaryButton: change.destructive ? .destructive(Text("确认"), action: apply)
                                                                       : .default(Text("确认"), action: apply),
                                     secondaryButton: .cancel(Text("取消")))
                    }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }.frame(width: 620, height: 470).background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: page) { _ in model.recordingKey = nil; model.keyHint = "" }
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
        .alert("清空系统剪贴板？", isPresented: Binding(
            get: { clipboardRevision != nil }, set: { if !$0 { clipboardRevision = nil } }
        ), presenting: clipboardRevision) { revision in
            Button("取消", role: .cancel) {}
            Button("清空剪贴板", role: .destructive) { model.clearClipboard(ifUnchanged: revision) }
        } message: { _ in
            Text("当前可粘贴的内容将被清空，顺序粘贴将结束。已保存的历史会保留。")
        }
        .alert("清空所有记录、收藏和自定义分组？", isPresented: $confirmClear) {
            Button("取消", role: .cancel) { model.clearReview = nil }
            Button("清空", role: .destructive) { model.confirmClearHistory() }
        } message: { Text(model.clearReview?.clearMessage ?? "") }
    }
}

private struct UpdateSettings: View {
    @ObservedObject var checker: UpdateChecker
    private typealias Expansion = State<Bool>
    @Expansion private var expanded = false

    var body: some View {
        SettingsGroup("软件更新") {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Memora " + AppVersion.current.label).font(.headline)
                    if checker.checking {
                        Text("正在检查更新…").foregroundStyle(.secondary)
                    } else if let date = checker.lastChecked {
                        Text("上次检查 " + date.formatted(date: .abbreviated, time: .shortened))
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if checker.checking { ProgressView().controlSize(.small) }
                Button("检查更新", action: checker.check).disabled(checker.checking)
            }
            if let failure = checker.failure {
                Text(failure).foregroundStyle(.orange)
                Link("前往官网下载", destination: URL(string: "https://chingz0509.github.io/Memora/")!)
            }
            if let release = checker.available {
                Divider()
                Text("可用更新  " + release.version.label).font(.headline).foregroundStyle(Color.accentColor)
                if !release.notes.isEmpty {
                    Text(verbatim: release.notes).font(.callout).lineSpacing(3)
                        .lineLimit(expanded ? nil : 3).fixedSize(horizontal: false, vertical: true)
                    if release.notes.count > 55 || release.notes.components(separatedBy: .newlines).count > 3 {
                        Button(expanded ? "收起" : "展开更新说明") { expanded.toggle() }.buttonStyle(.link)
                    }
                }
                HStack {
                    Link("立即下载", destination: release.download).buttonStyle(.borderedProminent)
                    if checker.skipped == release.id {
                        Text("已跳过此构建").foregroundStyle(.secondary)
                    } else {
                        Button("跳过此构建", action: checker.skip)
                    }
                    Spacer()
                    Link("发布详情", destination: release.details)
                }
                Text("浏览器下载后需手动安装。退出前请保留所需记录，默认退出即清空。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else if checker.latest != nil && checker.failure == nil && !checker.checking {
                Label("未发现更新", systemImage: "checkmark.circle.fill").foregroundStyle(.secondary)
            }
            Divider()
            Toggle("自动检查更新", isOn: Binding(get: { checker.automatic }, set: checker.setAutomatic))
            Text("检查时联网读取 GitHub 公开发布信息。开启后每天检查一次，包含测试版，不会自动下载安装。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        SettingsGroup {
            Text("让复制拥有记忆。").font(.headline)
            Text("默认在本机处理，不收集使用统计。主动获取网页信息会访问所选网址。反馈问题时请勿提供剪贴板原文，截图请打码。")
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
