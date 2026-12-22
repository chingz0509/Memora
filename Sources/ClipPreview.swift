import SwiftUI
import Quartz

private struct FileQuickLook: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame: .zero, style: .normal)!
        view.autostarts = false
        view.previewItem = url as NSURL
        return view
    }
    func updateNSView(_ view: QLPreviewView, context: Context) {}
    static func dismantleNSView(_ view: QLPreviewView, coordinator: ()) {
        view.close()
    }
}

struct ClipPreview: View {
    @ObservedObject var model: Controller
    let clip: Clip
    private typealias FileIndex = State<Int>
    @FileIndex private var fileIndex = 0
    private typealias ZoomState = State<Bool>
    @ZoomState private var zoomed = false

    private typealias Reveal = State<Bool>
    @Reveal private var revealed = false
    private var masked: Bool { model.masksPreview(clip) && !revealed }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: model.closePreview) {
                Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
            }.buttonStyle(.plain).help("关闭预览  空格 / Esc").accessibilityLabel("关闭预览")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Label(clip.kind.rawValue, systemImage: clip.kind.icon).font(.headline)
                    SearchText.label(clip.source, query: model.matchQuery).foregroundStyle(.secondary)
                }.fixedSize()
                Text(clip.kind.rawValue).font(.headline).fixedSize()
                EmptyView()
            }
            Spacer(minLength: 0)
            Button { model.detailTarget = clip } label: { Image(systemName: "info.circle") }
                .help("内容详情").accessibilityLabel("内容详情")
            if revealed {
                Button { revealed = false } label: { Image(systemName: "eye.slash") }
                    .help("重新隐藏").accessibilityLabel("重新隐藏")
            }
            if !masked && clip.kind == .link && !model.demo {
                Menu("链接") { LinkCommands(model: model, clip: clip) }.fixedSize()
            }
            if clip.canPasteRichText {
                Menu("格式") {
                    Button("原格式  ⌥↩") { model.choose(clip, plainOnly: false) }
                    Button("纯文本  ⇧↩") { model.choose(clip, plainOnly: true) }
                }.fixedSize()
            }
            if !model.demo, !masked, clip.editableText != nil {
                Button { model.startEditing(clip) } label: { Image(systemName: "square.and.pencil") }
                    .help("编辑后复制  ⌘E").accessibilityLabel("编辑后复制")
            }
            if clip.kind == .picture {
                Button { zoomed.toggle() } label: { Image(systemName: zoomed ? "minus.magnifyingglass" : "plus.magnifyingglass") }
                    .help(zoomed ? "适应窗口" : "放大查看").accessibilityLabel(zoomed ? "适应窗口" : "放大查看")
            }
            let count = model.visible.count
            Button { model.select(model.index - 1) } label: { Image(systemName: "chevron.left") }
                .disabled(model.index == 0).help("上一条")
            Text("\(model.index + 1) / \(count)").monospacedDigit().foregroundStyle(.secondary).fixedSize()
            Button { model.select(model.index + 1) } label: { Image(systemName: "chevron.right") }
                .disabled(model.index + 1 >= count).help("下一条")
            Button(model.prefs.directPaste ? "粘贴  ↩" : "复制  ↩") { model.choose(clip) }
                .buttonStyle(.borderedProminent).disabled(model.demo)
        }.padding(.horizontal, 20).frame(height: 60)
    }

    private func textContent(_ text: String) -> some View {
        Group {
            if !model.matchQuery.isEmpty && !model.demo {
                MatchNavigator(text: text, query: model.matchQuery)
            } else {
                ScrollView {
                    SearchText.label(text, query: model.matchQuery).font(.system(size: 16)).lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(20)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder private var picture: some View {
        if let data = clip.image, let image = NSImage(data: data) {
            ImageMatches(model: model, clip: clip, image: image, zoomed: zoomed)
                .id(model.matchQuery)
        } else {
            Text("无法显示这张图片")
        }
    }

    @ViewBuilder private var files: some View {
        if clip.files.indices.contains(fileIndex) {
            let url = clip.files[fileIndex]
            VStack(spacing: 12) {
                if clip.files.count > 1 {
                    Picker("文件", selection: $fileIndex) {
                        ForEach(clip.files.indices, id: \.self) { i in
                            Text(clip.files[i].lastPathComponent).tag(i)
                        }
                    }.frame(maxWidth: 420)
                }
                if FileManager.default.fileExists(atPath: url.path) {
                    FileQuickLook(url: url).id(url)
                } else {
                    if !model.demo {
                        Button("重新定位文件…") { model.findReplacement(clip, at: fileIndex) }
                    }
                    Text("找不到原文件，可能已被移动或删除。")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                SearchText.label(url.path, query: model.matchQuery).lineLimit(2).truncationMode(.middle).foregroundStyle(.secondary)
            }
        } else {
            Label(clip.content, systemImage: "doc").font(.title2)
        }
    }

    @ViewBuilder private var content: some View {
        switch clip.kind {
        case .picture: picture
        case .files: files
        case .color: Swatch(hex: clip.content.trimmingCharacters(in: .whitespacesAndNewlines), query: model.matchQuery)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        case .text, .link:
            if model.demo { textContent(clip.content) }
            else { textContent(clip.content).textSelection(.enabled) }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if masked {
                VStack(spacing: 12) {
                    Image(systemName: "eye.slash").font(.largeTitle).foregroundStyle(.secondary)
                    Text(clip.maskReason).font(.headline)
                    Button("临时显示") { revealed = true }
                    Text("切换记录或关闭预览后会自动隐藏").font(.callout).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                content.frame(maxWidth: .infinity, maxHeight: .infinity).padding(20)
                if !model.demo { FieldStrip(model: model, clip: clip) }
            }
        }.onChange(of: model.interfaceLocked) { if $0 { revealed = false } }
        .onAppear {
            if clip.kind == .files, !model.matchQuery.isEmpty,
               let hit = clip.files.firstIndex(where: { SearchText.matches($0.path, query: model.matchQuery) }) {
                fileIndex = hit
            }
        }
    }
}

extension ExtractedField {
    var label: String {
        kind.rawValue + " · " + String(value.prefix(72)).replacingOccurrences(of: "\n", with: " ") + (value.count > 72 ? "…" : "")
    }
}

private struct FieldStrip: View {
    @ObservedObject var model: Controller
    let clip: Clip
    private typealias Fields = State<[ExtractedField]>
    @Fields private var fields = [ExtractedField]()

    var body: some View {
        VStack(spacing: 0) {
            if !fields.isEmpty {
                Divider()
                HStack(spacing: 12) {
                    Label("提取并复制", systemImage: "doc.on.doc").font(.callout).foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(fields, id: \.self) { field in
                                Button { model.copyField(field, from: clip) } label: {
                                    Text(field.label).lineLimit(1).truncationMode(.middle).frame(maxWidth: 280)
                                }.help("复制" + field.kind.rawValue + "\n" + String(field.value.prefix(500)))
                            }
                        }
                    }
                }.padding(.horizontal, 20).frame(height: 48)
            }
        }
        .onAppear { fields = ExtractedField.items(in: clip) }
        .onChange(of: clip.recognition) { _ in fields = ExtractedField.items(in: clip) }
        .onChange(of: clip.content) { _ in fields = ExtractedField.items(in: clip) }
    }
}
