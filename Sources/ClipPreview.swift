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

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: model.closePreview) {
                Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
            }.buttonStyle(.plain).help("关闭预览  空格 / Esc").accessibilityLabel("关闭预览")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Label(clip.kind.rawValue, systemImage: clip.kind.icon).font(.headline)
                    SearchText.label(clip.source, query: model.query).foregroundStyle(.secondary)
                }.fixedSize()
                Text(clip.kind.rawValue).font(.headline).fixedSize()
                EmptyView()
            }
            Spacer(minLength: 0)
            Button { model.detailTarget = clip } label: { Image(systemName: "info.circle") }
                .help("内容详情").accessibilityLabel("内容详情")
            if clip.kind == .link && !model.demo {
                Menu("链接") { LinkCommands(model: model, clip: clip) }.fixedSize()
            }
            if clip.canPasteRichText {
                Menu("格式") {
                    Button("原格式  ⌥↩") { model.choose(clip, plainOnly: false) }
                    Button("纯文本  ⇧↩") { model.choose(clip, plainOnly: true) }
                }.fixedSize()
            }
            if !model.demo, clip.editableText != nil {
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
            if !model.query.isEmpty && !model.demo {
                MatchNavigator(text: text, query: model.query)
            } else {
                ScrollView {
                    SearchText.label(text, query: model.query).font(.system(size: 16)).lineSpacing(5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(20)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background, in: RoundedRectangle(cornerRadius: 12))
    }

    private var recognition: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("图片文字", systemImage: "text.viewfinder").font(.headline)
                Spacer()
                if clip.recognizedText != nil {
                    Button("复制文字") { model.copyRecognizedText(clip) }
                }
            }
            switch clip.recognition {
            case .pending:
                HStack { ProgressView().controlSize(.small); Text("正在本机识别…") }
            case .failed:
                Text("图片文字识别失败").foregroundStyle(.secondary)
                Button("重试") { model.retryRecognition(clip) }
            case .finished(let text, _):
                textContent(text).textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private var picture: some View {
        if let data = clip.image, let image = NSImage(data: data) {
            let picture = SearchPicture(image: image, boxes: clip.recognition.highlightBoxes(for: model.query))
            GeometryReader { proxy in
                let wide = proxy.size.width >= 680
                let layout = wide ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 16))
                layout {
                    if zoomed {
                        ScrollView([.horizontal, .vertical]) {
                            picture
                                .frame(width: max(image.size.width, proxy.size.width * 1.5))
                                .accessibilityLabel(clip.content)
                        }
                    } else {
                        picture
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .accessibilityLabel(clip.content)
                    }
                    if !model.demo && clip.recognition != .finished("") {
                        recognition.frame(width: wide ? proxy.size.width * 0.35 : nil,
                                          height: wide ? nil : proxy.size.height * 0.4)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if clip.recognition == .finished("") {
                        Text("未识别到文字").font(.callout).padding(8)
                            .background(.regularMaterial, in: Capsule()).padding(8)
                    }
                }
            }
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
                SearchText.label(url.path, query: model.query).lineLimit(2).truncationMode(.middle).foregroundStyle(.secondary)
            }
        } else {
            Label(clip.content, systemImage: "doc").font(.title2)
        }
    }

    @ViewBuilder private var content: some View {
        switch clip.kind {
        case .picture: picture
        case .files: files
        case .color: Swatch(hex: clip.content.trimmingCharacters(in: .whitespacesAndNewlines), query: model.query)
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
            content.frame(maxWidth: .infinity, maxHeight: .infinity).padding(20)
        }.onAppear {
            if clip.kind == .files, !model.query.isEmpty,
               let hit = clip.files.firstIndex(where: { SearchText.matches($0.path, query: model.query) }) {
                fileIndex = hit
            }
        }
    }
}
