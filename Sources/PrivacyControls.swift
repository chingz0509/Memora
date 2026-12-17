import SwiftUI

struct PrivacyControls: View {
    @ObservedObject var model: Controller

    var body: some View {
        Group {
            SettingsGroup("应用锁") {
                Toggle("查看历史和设置时验证身份", isOn: Binding(
                    get: { model.prefs.appLock == true }, set: model.setAppLock))
                    .disabled(model.authContext != nil)
                if model.prefs.appLock == true {
                    Button("立即锁定", action: model.lockNow)
                }
                Text("通过 Mac 系统验证。收起面板并关闭设置后自动锁定，后台记录不受影响。保持面板打开时，请离开前手动锁定。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            SettingsGroup("快捷隐私操作") {
                Toggle("启用全局快捷键", isOn: Binding(get: { model.prefs.privacyKeys == true }, set: {
                    model.prefs.privacyKeys = $0
                    model.installPrivacyKeys()
                }))
                Text("⌃⌥⌘P 暂停或继续记录　·　⌃⌥⌘S 跳过下一次复制")
                    .font(.callout).foregroundStyle(.secondary)
                if !model.privacyKeyWarning.isEmpty { Text(model.privacyKeyWarning).foregroundStyle(.orange) }
                Button(model.skipNext ? "取消跳过" : "跳过下一次复制", action: model.toggleSkip)
                    .disabled(!model.recording)
                Toggle("跳过可能敏感的文字", isOn: Binding(
                    get: { model.prefs.filterSensitive == true }, set: { model.prefs.filterSensitive = $0 }))
                Text("仅检查新复制的文字，如 4–8 位纯数字、验证码、带标签的密码与部分密钥。可能误判或漏判，不检查图片、文件和手动另存的记录。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            SettingsGroup("自动清空系统剪贴板") {
                Picker("复制后", selection: Binding(get: { model.prefs.autoClearSeconds ?? 0 }, set: {
                    model.cancelAutoClear()
                    model.prefs.autoClearSeconds = $0
                })) {
                    Text("关闭").tag(0)
                    Text("30 秒").tag(30)
                    Text("1 分钟").tag(60)
                    Text("5 分钟").tag(300)
                }
                Text("适用于 Memora 写入的内容和记录期间检测到的外部复制，包括主动跳过的内容。排除应用或保密标记的外部复制除外。只清空同一次复制，不删除历史。更改计时或退出会取消倒计时。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.disabled(model.demo)
    }
}

struct ExpirySheet: View {
    @ObservedObject var model: Controller
    let clip: Clip
    private typealias Deadline = State<Date>
    @Deadline private var date = Date().addingTimeInterval(3600)

    private func save(_ value: Date?) {
        guard model.expiryTarget?.id == clip.id else { return }
        model.expiryTarget = nil
        model.setExpiry(clip, date: value)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("到期自动删除").font(.headline)
            DatePicker("删除时间", selection: $date, in: Date()..., displayedComponents: [.date, .hourAndMinute])
            Text("到期会删除该条记录，即使已收藏、置顶或分组。不能撤销。原文件、系统剪贴板和已导出的备份不受影响。")
                .fixedSize(horizontal: false, vertical: true)
            Text("普通记录仍可能因容量或保存范围提前清理。").font(.callout).foregroundStyle(.secondary)
            HStack {
                if clip.expiresAt != nil { Button("取消到期") { save(nil) } }
                Spacer()
                Button("返回") { model.expiryTarget = nil }.keyboardShortcut(.cancelAction)
                Button("确认设置", role: .destructive) { save(date) }.disabled(date <= Date())
            }
        }.padding(22).frame(width: 396).onAppear {
            if let expiry = clip.expiresAt, expiry > Date() { date = expiry }
        }
    }
}

@MainActor extension Controller {
    func updateExpiryTimer() {
        let next = [history.clips.compactMap(\.expiresAt).min(), draftContext?.expiry].compactMap { $0 }.min()
        guard next != deadlineTimer?.fireDate else { return }
        deadlineTimer?.invalidate()
        deadlineTimer = nil
        guard let next else { return }
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.deadlineTimer = nil
                self?.pruneHistory()
            }
        }
        deadlineTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func setExpiry(_ item: Clip, date: Date?) {
        guard !demo, !locked, !interfaceLocked,
              let i = history.clips.firstIndex(where: { $0.id == item.id && $0.time == item.time }),
              !history.clips[i].expired, date.map({ $0 > Date() }) ?? true else {
            note = "记录或时间已变化，请重试"
            return
        }
        history.clips[i].expiresAt = date
        if let context = draftContext, context.ids.contains(item.id) {
            let sources = history.clips.filter { context.ids.contains($0.id) }
            var deadlines = sources.compactMap(\.expiresAt)
            if sources.count < context.ids.count, let prior = context.expiry { deadlines.append(prior) }
            draftContext?.expiry = deadlines.min()
            updateExpiryTimer()
        }
        persistHistory()
        note = date.map { "到期删除 · " + $0.formatted(date: .abbreviated, time: .shortened) } ?? "已取消到期"
    }
}
