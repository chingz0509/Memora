import SwiftUI
import ServiceManagement

private struct SettingsGroup<Content: View>: View {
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
    private var page: Int { model.settingsPage }
    @FlagState private var confirmSave = false
    @FlagState private var confirmErase = false
    @FlagState private var confirmClear = false
    @FlagState private var login = false
    @NoteState private var loginNote = ""
    @FlagState private var trusted = false
    private var version: String { AppVersion.current.version }
    private let sections = ["通用", "历史记录", "隐私", "关于"]
    private let symbols = ["gearshape", "clock.arrow.circlepath", "hand.raised", "info.circle"]

    private func refresh() {
        #if !PREVIEW
        login = SMAppService.mainApp.status == .enabled
        if login { loginNote = "" }
        trusted = AXIsProcessTrusted()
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
            SettingsGroup("启动") {
                LabeledContent("登录 Mac 时启动") { Toggle("", isOn: Binding(get: { login }, set: setLogin)).labelsHidden() }
                if !loginNote.isEmpty {
                    Text(loginNote).font(.callout).foregroundStyle(.orange)
                    Button("查看登录项") { SMAppService.openSystemSettingsLoginItems() }
                }
                LabeledContent("下次启动时自动记录") { Toggle("", isOn: $model.prefs.resume).labelsHidden() }
                    .disabled(!model.recording)
                Text("先开启记录才能启用。手动暂停会关闭自动记录，定时暂停会保留此设置。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                LabeledContent("静默启动") {
                    Toggle("", isOn: Binding(get: { model.prefs.silentLaunch == true },
                                             set: { model.prefs.silentLaunch = $0 })).labelsHidden()
                }
                Text("启动时只显示菜单栏图标。首次使用或存档无法解锁时仍会打开面板。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            SettingsGroup("快捷键与粘贴") {
                Picker("呼出面板", selection: $model.prefs.shortcut) {
                    ForEach(Preferences.keys.indices, id: \.self) { i in
                        Text(Preferences.keys[i].0).tag(i)
                    }
                }.onChange(of: model.prefs.shortcut) { _ in if !model.demo { model.installKey() } }
                if !model.demo && !model.shortcut {
                    Text("快捷键不可用，请更换组合。").foregroundStyle(.orange)
                }
                Picker("区域截图", selection: Binding(get: { model.prefs.captureShortcut ?? 0 }, set: {
                    model.prefs.captureShortcut = $0
                    if !model.demo { model.installCaptureKey() }
                })) {
                    ForEach(Preferences.captureKeys.indices, id: \.self) { i in
                        Text(Preferences.captureKeys[i].0).tag(i)
                    }
                }
                if !model.demo && model.prefs.captureKey.2 != 0 && !model.captureKeyAvailable {
                    Text("截图快捷键不可用，请换一个组合，或点面板上的相机。").foregroundStyle(.orange)
                }
                Text("拖动框选，松开复制，Esc 取消。记录开启时会加入历史并识别文字，暂停时只复制。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                LabeledContent("回车、双击或 ⌘1–9 直接粘贴") { Toggle("", isOn: $model.prefs.paste).labelsHidden() }
                if model.prefs.paste && !trusted {
                    Text("需要辅助功能权限。未授权时仅复制，请按 ⌘V 粘贴。").foregroundStyle(.secondary)
                    Button("申请辅助功能权限") {
                        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
                        trusted = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
                    }
                } else {
                    Text(model.prefs.paste ? "将向原应用发送 ⌘V。右键可单独复制。" : "回车、双击或按 ⌘1–9 复制后，按 ⌘V 粘贴。")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }
    private var history: some View {
        Group {
            if !model.storageMessage.isEmpty {
                SettingsGroup {
                    Text(model.storageMessage).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    if model.locked {
                        Button("重试解锁") { model.loadArchive() }
                    } else if model.saveFailed {
                        Button("重新保存") { model.persistHistory() }
                    }
                }
            }
            SettingsGroup("本机存储") {
                LabeledContent("加密保存到这台 Mac") { Toggle("", isOn: Binding(get: { model.prefs.persist }, set: { value in
                    if value { confirmSave = true } else { confirmErase = true }
                })).labelsHidden() }
                Text(model.prefs.persist ? "保存本次已有和新复制的内容。收藏和工作分组不过期。密钥存入系统钥匙串。" : "仅在本次运行中保留。退出时，历史、收藏和工作分组都会清空。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if model.prefs.persist {
                    Text("取消最后一个收藏或工作标记后，普通记录的保留期从移出时重新计算。")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Picker("普通记录保留", selection: $model.prefs.days) {
                        ForEach([1,7,30], id: \.self) { days in Text(String(days) + " 天").tag(days) }
                    }.onChange(of: model.prefs.days) { _ in model.pruneHistory() }
                }
                Picker("历史条数上限", selection: $model.prefs.limit) {
                    ForEach([50,100,200,500], id: \.self) { n in Text(String(n) + " 条").tag(n) }
                }.onChange(of: model.prefs.limit) { _ in model.pruneHistory() }
                Text("总容量约 64 MB。调低上限会立即清理较早的普通记录，优先保留收藏和工作。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if !model.capacityWarning.isEmpty {
                    Text(model.capacityWarning).font(.callout).foregroundStyle(.orange)
                }
            }
            SettingsGroup {
                Button("清空全部记录…", role: .destructive) { confirmClear = true }
                    .disabled(model.demo || (model.history.clips.isEmpty && !model.prefs.persist))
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
                Text("会跳过部分密码管理器与标为保密的内容。复制密码、验证码等信息前，建议先暂停。")
                    .font(.callout).foregroundStyle(.secondary)
            }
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
            SettingsGroup("不记录这些应用") {
                ForEach(model.prefs.excluded.keys.sorted(), id: \.self) { id in
                    HStack {
                        Text(model.prefs.excluded[id] ?? id).help(id)
                        Spacer()
                        Button("移除") { model.prefs.excluded.removeValue(forKey: id) }
                    }
                }
                Button("添加应用…") { model.pickExcluded() }
                Text("按复制时检测到的前台应用判断，快速切换可能导致误判。已有记录不会自动删除。")
                    .font(.callout).foregroundStyle(.secondary)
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
                    default:
                        UpdateSettings(checker: model.updates)
                    }
                    }.padding(20)
                }.id(page).toggleStyle(.switch).pickerStyle(.menu)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }.frame(width: 620, height: 470).background(Color(nsColor: .windowBackgroundColor))
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
        .alert("在本机加密保存记录？", isPresented: $confirmSave) {
            Button("取消", role: .cancel) {}
            Button("开启保存") { model.setPersistence(true) }
        } message: {
            Text("将保存本次已有及新记录，包括可能的敏感内容。普通记录保留 " + String(model.prefs.days) + " 天，收藏和工作分组不过期。")
        }
        .alert("关闭保存并删除本地存档？", isPresented: $confirmErase) {
            Button("取消", role: .cancel) {}
            Button("删除存档", role: .destructive) { model.setPersistence(false) }
        } message: { Text("包括收藏和工作分组。当前面板内的内容仍可使用，退出后清空。") }
        .alert("清空所有记录、收藏和工作分组？", isPresented: $confirmClear) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) { model.clearHistory() }
        } message: { Text("本地存档也将删除。不会清空系统剪贴板。") }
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
            Text("不上传剪贴板内容，不收集使用统计。反馈问题时请勿提供剪贴板原文，截图请打码。")
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
