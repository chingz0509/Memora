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
    typealias PageState = State<Int>
    private typealias FlagState = State<Bool>
    private typealias NoteState = State<String>
    @PageState var page = 0
    @FlagState private var confirmSave = false
    @FlagState private var confirmErase = false
    @FlagState private var confirmClear = false
    @FlagState private var login = false
    @NoteState private var loginNote = ""
    @FlagState private var trusted = false
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.5.0"
    }
    private var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "10"
    }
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
                Text("先开启记录才能启用。暂停记录时会关闭自动记录。").font(.callout).foregroundStyle(.secondary)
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
            SettingsGroup("本机存储") {
                LabeledContent("加密保存到这台 Mac") { Toggle("", isOn: Binding(get: { model.prefs.persist }, set: { value in
                    if value { confirmSave = true } else { confirmErase = true }
                })).labelsHidden() }
                Text(model.prefs.persist ? "保存本次已有和新复制的内容。收藏和工作分组不过期。密钥存入系统钥匙串。" : "仅在本次运行中保留。退出时，历史、收藏和工作分组都会清空。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if model.prefs.persist {
                    Picker("普通记录保留", selection: $model.prefs.days) {
                        ForEach([1,7,30], id: \.self) { days in Text(String(days) + " 天").tag(days) }
                    }.onChange(of: model.prefs.days) { _ in model.pruneHistory() }
                }
                Picker("历史条数上限", selection: $model.prefs.limit) {
                    ForEach([50,100,200,500], id: \.self) { n in Text(String(n) + " 条").tag(n) }
                }.onChange(of: model.prefs.limit) { _ in model.pruneHistory() }
                Text("总容量约 64 MB。调低上限会立即清理较早的普通记录，优先保留收藏和工作。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            SettingsGroup {
                if !model.storageMessage.isEmpty { Text(model.storageMessage).foregroundStyle(.orange) }
                Button("清空全部记录…", role: .destructive) { confirmClear = true }
                    .disabled(model.demo || (model.history.clips.isEmpty && !model.prefs.persist))
            }
        }
    }
    private var privacy: some View {
        Group {
            SettingsGroup("暂停与恢复") {
                Button(model.recording ? "暂停记录" : "继续记录") { model.record() }.disabled(model.demo)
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
                    Button { page = i } label: {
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
                    SettingsGroup("Memora \(version) · 构建 \(buildNumber)") {
                            Text("让复制拥有记忆。").font(.headline)
                            Text("本地运行，不上传剪贴板内容，不收集使用统计。")
                            Text("欢迎向邀请你的人反馈使用场景、操作步骤和 macOS 版本。请勿提供剪贴板原文，截图请打码。")
                        }
                    }
                    }.padding(20)
                }.toggleStyle(.switch).pickerStyle(.menu)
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
