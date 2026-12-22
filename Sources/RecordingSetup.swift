import SwiftUI
import ServiceManagement

@MainActor extension Controller {
    func setCapture(_ kind: Kind, enabled: Bool) {
        var ignored = prefs.ignoredKinds ?? []
        if enabled { ignored.remove(kind) }
        else { ignored.insert(kind) }
        guard ignored.count < Kind.allCases.count else { return }
        // A pending copy made while this type was disabled must stay excluded.
        if enabled { poll() }
        prefs.ignoredKinds = ignored
        if kind == .picture { refreshSystemShots() }
    }

    var returnHint: String {
        if !prefs.directPaste { return "↩ 复制  ·  ⌘V 粘贴" }
        guard let target = destination, !target.isTerminated else { return "⌘C 复制" }
        return "↩ 粘贴到" + (target.localizedName ?? "原应用")
    }
}

struct CaptureTypes: View {
    @ObservedObject var model: Controller
    var body: some View {
        SettingsGroup("收录类型") {
            HStack(spacing: 12) {
                ForEach(Kind.allCases, id: \.self) { kind in
                    Toggle(kind.rawValue, isOn: Binding(get: { model.prefs.records(kind) },
                        set: { model.setCapture(kind, enabled: $0) }))
                        .toggleStyle(.checkbox).fixedSize()
                        .disabled(model.prefs.records(kind) && model.prefs.ignoredKinds?.count == Kind.allCases.count - 1)
                }
            }
            Text("只影响新收录的内容。组合中含关闭的类型时整组跳过。关闭图片也会停止收录截图。要停止所有收录，请暂停记录。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ReturnAction: View {
    @ObservedObject var model: Controller
    let clip: Clip

    var body: some View {
        Button { model.choose(clip, copyOnly: model.destination?.isTerminated != false) } label: {
            Text(model.returnHint).lineLimit(1).truncationMode(.middle)
        }.buttonStyle(.plain).fontWeight(.medium).help(model.returnHint)
    }
}

struct CardActions: View {
    @ObservedObject var model: Controller
    let clip: Clip

    private var storage: String {
        switch model.prefs.storage {
        case .session: return "退出即清空 · 设置"
        case .favorites: return clip.star ? "收藏已设为保留" : "仅收藏保留"
        case .all: return "本机加密保存"
        }
    }

    var body: some View {
        GeometryReader { bounds in
            HStack(spacing: bounds.size.width < 560 ? 8 : 14) {
                ReturnAction(model: model, clip: clip)
                if bounds.size.width >= 560, !model.masksPreview(clip), let hit = clip.recognition.matches(for: model.matchQuery, limit: 1, locate: false).first {
                    Button("复制命中行") { model.copyMatchedLine(clip, hit: hit) }
                        .buttonStyle(.link).fixedSize().help(hit.line)
                }
                if clip.recognizedText != nil {
                    Button("复制图片文字  ⌘↩") { model.copyRecognizedText(clip) }
                        .buttonStyle(.link).fixedSize()
                }
                Spacer(minLength: 0)
                if bounds.size.width >= (clip.recognizedText == nil ? 540 : 800) {
                    HStack(spacing: 14) {
                        if !model.query.isEmpty { Text("↑↓ 选卡") }
                        Text(model.query.isEmpty ? "空格 预览" : "⌘Y 预览")
                        Text("⌘D 收藏")
                    }.foregroundStyle(.secondary).fixedSize()
                }
                Button(storage, action: model.showHistorySettings).buttonStyle(.link)
                    .help(model.prefs.storage == .all ? model.prefs.regularRetention : model.retentionHint).fixedSize()
            }
            .font(.callout).padding(.horizontal, bounds.size.width < 560 ? 14 : 22)
            .frame(height: 28)
        }.frame(height: 28)
    }
}
