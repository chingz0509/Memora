import SwiftUI
import UniformTypeIdentifiers

struct BackupControls: View {
    @ObservedObject var model: Controller
    private typealias Flag = State<Bool>
    @Flag private var opened = false
    @Flag private var exporting = false

    var body: some View {
        SettingsGroup("加密备份与恢复") {
            HStack {
                Button("导出备份…") { exporting = true; opened = true }
                    .disabled(model.history.clips.isEmpty && model.groups.isEmpty)
                Button("恢复备份…") { exporting = false; opened = true }
            }.disabled(model.demo || model.locked)
            if !model.recoverySummary.isEmpty {
                Text("上次恢复 · " + model.recoverySummary).fixedSize(horizontal: false, vertical: true)
            }
            Text("使用独立密码。备份包含分组、备注和文件路径，不包含原文件或设置。清空历史不会删除导出的备份。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .sheet(isPresented: $opened) {
            BackupSheet(model: model, exporting: exporting, onlyStars: model.prefs.storage == .favorites)
        }
    }
}

private struct BackupSheet: View {
    @ObservedObject var model: Controller
    let exporting: Bool
    private typealias Flag = State<Bool>
    private typealias Input = State<String>
    private typealias Snapshot = State<LibrarySnapshot?>
    @Flag private var onlyStars: Bool
    @Flag private var busy = false
    @Input private var password = ""
    @Input private var repeatPassword = ""
    @Input private var message = ""
    @Snapshot private var pending: LibrarySnapshot?
    @Environment(\.dismiss) private var dismiss

    init(model: Controller, exporting: Bool, onlyStars: Bool) {
        self.model = model
        self.exporting = exporting
        self._onlyStars = Flag(initialValue: onlyStars)
    }

    private func run() {
        guard !busy, !model.demo, !model.locked else { return }
        if let pending {
            do {
                try model.mergeLibrary(pending)
                model.feedback.display("备份已合并")
                dismiss()
            } catch { message = error.localizedDescription }
            return
        }
        let picker: NSSavePanel
        if exporting {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "Memora-\(Date().formatted(.iso8601.year().month().day())).memora"
            picker = panel
        } else {
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = false
            panel.canChooseDirectories = false
            picker = panel
        }
        picker.allowedContentTypes = [UTType(filenameExtension: "memora") ?? .data]
        guard picker.runModal() == .OK, let url = picker.url else { return }
        guard url.pathExtension.lowercased() == "memora",
              url.resolvingSymlinksInPath() != model.archive.url.resolvingSymlinksInPath() else {
            message = "请选择 .memora 备份文件。"
            return
        }
        let input = exporting ? model.exportSnapshot(onlyStars: onlyStars) : nil
        let secret = password
        busy = true
        message = ""
        Task { @MainActor in
            defer { busy = false; password = ""; repeatPassword = "" }
            do {
                let result = try await Task.detached(priority: .userInitiated) { () throws -> LibrarySnapshot? in
                    if let input {
                        let data = try PortableBackup.encode(input, password: secret)
                        try data.write(to: url, options: .atomic)
                        return nil
                    }
                    return try PortableBackup.read(url, password: secret)
                }.value
                if let result { pending = result }
                else { model.feedback.display("加密备份已导出"); dismiss() }
            } catch {
                message = (error as? RecoveryError)?.localizedDescription ??
                    (exporting ? "备份未写入，请检查保存位置。" : "读取失败，请检查文件和权限。")
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(exporting ? "导出加密备份" : "恢复加密备份").font(.title2.bold())
            if let pending {
                Text("备份含 \(pending.clips.count) 条记录、\(pending.groups.count) 个分组")
                Text("按内容合并，同名分组合并，已有备注优先。容量不足时取消整次恢复。新恢复的普通记录从现在起算保留期。")
                Text(model.prefs.storage.hint).foregroundStyle(.secondary)
            } else {
                if exporting {
                    Picker("导出范围", selection: $onlyStars) {
                        Text("仅收藏").tag(true)
                        Text("全部记录").tag(false)
                    }.pickerStyle(.segmented)
                    Text("将导出 \(model.exportSnapshot(onlyStars: onlyStars).clips.count) 条记录和全部分组名称。请保管好密码，遗失后无法恢复。")
                } else {
                    Text("先解密并核对数量，确认后才会合并。请只使用可信来源的备份。")
                }
                SecureField(exporting ? "备份密码，至少 10 个字符" : "备份密码", text: $password)
                if exporting {
                    SecureField("再次输入密码", text: $repeatPassword)
                    if !repeatPassword.isEmpty && password != repeatPassword {
                        Text("两次输入的密码不一致").foregroundStyle(.orange)
                    }
                }
            }
            if !message.isEmpty { Text(message).foregroundStyle(.orange) }
            HStack {
                if busy { ProgressView().controlSize(.small) }
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(pending != nil ? "确认合并" : exporting ? "选择保存位置…" : "选择备份…", action: run)
                    .keyboardShortcut(.defaultAction)
                    .disabled(pending == nil && (password.isEmpty || (exporting && (password.count < 10 || password != repeatPassword))))
            }
        }.disabled(busy).interactiveDismissDisabled(busy).padding(24).frame(width: 424)
    }
}
