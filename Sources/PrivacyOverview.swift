import SwiftUI

@MainActor extension Controller {
    var recordingSummary: String {
        if demo { return "示例模式 · 未记录" }
        if locked { return "存档未解锁 · 已暂停" }
        if !recording { return pauseHint ?? "记录已暂停" }
        if accessDenied { return "剪贴板访问受限" }
        return skipNext ? "将跳过下一次复制" : "正在本机记录"
    }

    var storageSummary: String {
        if demo { return "尚未开启记录" }
        if locked { return "存档未解锁" }
        if saveFailed || !storageMessage.isEmpty { return "保存异常，请检查历史记录" }
        switch prefs.storage {
        case .all: return "本机加密保存"
        case .favorites: return "仅加密保存收藏"
        case .session: return "仅内存 · 退出清空"
        }
    }
}

struct PrivacyOverview: View {
    @ObservedObject var model: Controller
    @ObservedObject var updates: UpdateChecker
    let clearBoard: () -> Void

    private var usage: String {
        guard !model.locked, !model.demo else { return "—" }
        let bytes = model.history.used + model.history.favoriteBytes
        return "\(model.history.clips.count) 条 · 约 " + ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    var body: some View {
        SettingsGroup {
            HStack {
                Image(systemName: "circle.fill").font(.caption2)
                    .foregroundStyle(model.recording && !model.accessDenied && !model.skipNext ? Color.green : Color.secondary)
                Text(model.recordingSummary).font(.headline)
                Spacer()
                Button(model.recordingActionTitle) { model.record() }.disabled(model.demo)
            }
            if !model.demo, !model.locked {
                HStack {
                    if model.recording {
                        Button(model.skipNext ? "取消跳过" : "跳过下一次复制", action: model.toggleSkip)
                    }
                    if model.recording || model.pauseHint != nil {
                        Menu("定时暂停") { PauseOptions(model: model) }.fixedSize()
                    }
                    Spacer()
                    Button("清空剪贴板…", role: .destructive, action: clearBoard)
                }
            }
            Divider()
            LabeledContent("保存方式", value: model.storageSummary)
            LabeledContent("历史与收藏", value: usage)
            if !model.demo && model.prefs.storage == .all {
                Text(model.prefs.regularRetention).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("存储详情与清理") { model.settingsPage = 1 }.buttonStyle(.link)
        }
        SettingsGroup("保护概览") {
            Toggle("隐藏敏感内容预览", isOn: Binding(get: { model.prefs.hideSensitivePreviews != false },
                                                    set: { model.prefs.hideSensitivePreviews = $0 }))
                .disabled(model.demo)
            Text("遮挡疑似验证码、密码和密钥。图片检查完成前也会遮挡。仅影响预览，可能漏判。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            LabeledContent("敏感文字过滤", value: model.prefs.filterSensitive == true ? "已开启" : "已关闭")
            LabeledContent("应用锁", value: model.prefs.appLock == true ? "已开启" : "已关闭")
            LabeledContent("排除应用", value: "\(model.prefs.excluded.count) 个")
            DisclosureGroup("系统权限与用途") {
                PrivacyPermissions()
            }
            DisclosureGroup("联网行为") {
                Text("搜索和图片文字识别在本机完成。检查更新会访问 GitHub。只有你确认获取网页标题和图标时，才会访问所选网址及相关资源。")
                    .fixedSize(horizontal: false, vertical: true)
                Button(updates.automatic ? "自动检查更新已开启 · 管理" : "自动检查更新已关闭 · 管理") {
                    model.settingsPage = 3
                }.buttonStyle(.link)
            }
        }
        if model.recording { SettingsGroup("自定义暂停时长") { CustomPause(model: model) } }
    }
}

private struct PrivacyPermissions: View {
    private typealias Permission = State<Bool>
    @Permission private var paste = false
    @Permission private var capture = false

    private func refresh() {
        #if !PREVIEW && !LAUNCH_TESTS
        paste = CGPreflightPostEventAccess()
        capture = CGPreflightScreenCaptureAccess()
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LabeledContent("辅助功能 · 直接粘贴", value: paste ? "可用" : "未获授权")
            LabeledContent("屏幕录制 · 区域截图", value: capture ? "可用" : "未获授权")
            Text("仅在主动粘贴或框选截图时使用对应权限。手动复制无需辅助功能授权。")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .font(.callout)
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }
}
