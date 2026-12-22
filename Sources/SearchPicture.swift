import SwiftUI

struct SearchPicture: View {
    let image: NSImage
    let boxes: [CGRect]
    var thumbnail = false
    var active: CGRect? = nil

    var body: some View {
        if thumbnail, let first = boxes.first {
            GeometryReader { proxy in
                let size = proxy.size
                let scale = max(size.width / image.size.width, size.height / image.size.height)
                let width = image.size.width * scale
                let height = image.size.height * scale
                // Keep the usual center crop unless it would cut off the first match.
                picture.frame(width: width, height: height)
                    .offset(x: offset(width, size.width, first.midX, first.width),
                            y: offset(height, size.height, 1 - first.midY, first.height))
            }
        } else {
            picture
        }
    }

    private func offset(_ length: CGFloat, _ viewport: CGFloat, _ center: CGFloat, _ span: CGFloat) -> CGFloat {
        let crop = (length - viewport) / 2
        let position = center * length - crop
        let margin = span * length / 2 + 2
        if position >= margin && position <= viewport - margin { return -crop }
        return min(0, max(viewport - length, viewport / 2 - center * length))
    }

    private var picture: some View {
        Image(nsImage: image).resizable().aspectRatio(contentMode: thumbnail ? .fill : .fit)
            .overlay {
                if !boxes.isEmpty {
                    GeometryReader { proxy in
                        let size = proxy.size
                        let marks = Path { path in
                            for box in boxes {
                                // Vision measures from the bottom left of the uncropped image.
                                let rect = CGRect(x: box.minX * size.width, y: (1 - box.maxY) * size.height,
                                                  width: box.width * size.width, height: box.height * size.height)
                                path.addRoundedRect(in: rect.insetBy(dx: -0.5, dy: -0.5),
                                                    cornerSize: CGSize(width: 1.5, height: 1.5))
                            }
                        }
                        marks.fill(Color(red: 1, green: 0.85, blue: 0.37)).blendMode(.multiply)
                        marks.stroke(Color.orange.opacity(0.8), lineWidth: 1)
                        if let active {
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(Color.accentColor, lineWidth: 2)
                                .frame(width: active.width * size.width + 6, height: active.height * size.height + 6)
                                .position(x: active.midX * size.width, y: (1 - active.midY) * size.height)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
    }
}

struct ImageMatches: View {
    @ObservedObject var model: Controller
    let clip: Clip
    let image: NSImage
    let zoomed: Bool
    private typealias Hits = State<[OCRHit]>
    private typealias Position = State<Int>
    @Hits private var hits = [OCRHit]()
    @Position private var position = 0

    private var current: OCRHit? { hits.indices.contains(position) ? hits[position] : nil }

    private func refresh() {
        position = 0
        hits = clip.recognition.matches(for: model.matchQuery)
    }

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("图片文字", systemImage: "text.viewfinder").font(.headline)
                Spacer()
                if clip.recognizedText != nil {
                    Button("复制全部") { model.copyRecognizedText(clip) }.help("复制全部图片文字  ⌘↩")
                }
            }
            switch clip.recognition {
            case .pending:
                HStack { ProgressView().controlSize(.small); Text("正在本机识别…") }
            case .failed:
                Text("图片文字识别失败").foregroundStyle(.secondary)
                Button("重试") { model.retryRecognition(clip) }
            case .finished(let text, _, _):
                if let current {
                    HStack(spacing: 6) {
                        Text("\(position + 1) / \(hits.count)").monospacedDigit().font(.callout)
                        if hits.count > 1 {
                            Button { position = (position + hits.count - 1) % hits.count } label: {
                                Image(systemName: "chevron.up")
                            }.accessibilityLabel("上一处").help("上一处")
                            Button { position = (position + 1) % hits.count } label: {
                                Image(systemName: "chevron.down")
                            }.accessibilityLabel("下一处").help("下一处")
                        }
                        Spacer(minLength: 0)
                        Button("复制命中行") { model.copyMatchedLine(clip, hit: current) }
                            .buttonStyle(.borderedProminent).help(current.line)
                    }.controlSize(.small)
                }
                MatchView(text: text, hits: hits.map(\.range), position: position)
                    .id(text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.background, in: RoundedRectangle(cornerRadius: 12))
            }
            Spacer(minLength: 0)
        }
    }

    private var picture: some View {
        SearchPicture(image: image, boxes: hits.compactMap(\.box), active: current?.box)
            .accessibilityLabel(clip.content)
    }

    private var zoom: some View {
        GeometryReader { bounds in
            let width = max(image.size.width, bounds.size.width * 1.5)
            let height = width * image.size.height / max(1, image.size.width)
            ScrollViewReader { reader in
                ScrollView([.horizontal, .vertical]) {
                    picture.frame(width: width, height: height).overlay(alignment: .topLeading) {
                        if let box = current?.box {
                            Color.clear.frame(width: 1, height: 1).id(position)
                                .position(x: width * box.midX, y: height * (1 - box.midY))
                                .allowsHitTesting(false)
                        }
                    }
                }
                .task(id: current?.range) {
                    await Task.yield()
                    if !Task.isCancelled, current?.box != nil { reader.scrollTo(position, anchor: .center) }
                }
            }
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width >= 680
            let layout = wide ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 16))
            layout {
                if zoomed { zoom }
                else { picture.frame(maxWidth: .infinity, maxHeight: .infinity) }
                if !model.demo && (clip.recognizedText != nil || clip.recognition == .pending || clip.recognition == .failed) {
                    inspector.frame(width: wide ? proxy.size.width * 0.36 : nil,
                                    height: wide ? nil : proxy.size.height * 0.44, alignment: .topLeading)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if clip.recognition == .finished("") {
                    Text("未识别到文字").font(.callout).padding(8)
                        .background(.regularMaterial, in: Capsule()).padding(8)
                }
            }
        }
        .onAppear(perform: refresh)
        .onChange(of: clip.recognition) { _ in refresh() }
        .onChange(of: model.matchQuery) { _ in refresh() }
    }
}
