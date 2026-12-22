import SwiftUI
import UniformTypeIdentifiers

private struct ClipTime: View {
    let time: Date

    var body: some View {
        TimelineView(.periodic(from: time, by: 60)) { tick in
            let elapsed = max(0, Int(tick.date.timeIntervalSince(time) / 60))
            if elapsed < 1 {
                Text("刚刚")
            } else if elapsed < 60 {
                Text("\(elapsed) 分钟前")
            } else if elapsed < 1440 {
                Text("\(elapsed / 60) 小时前")
            } else {
                Text(time, format: .dateTime.month().day())
            }
        }
    }
}

struct Swatch: View {
    let hex: String
    var query = ""

    var body: some View {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        let red = Double(value >> 16) / 255
        let green = Double(value >> 8 & 255) / 255
        let blue = Double(value & 255) / 255
        let bright = red * 0.2126 + green * 0.7152 + blue * 0.0722 > 0.68
        Color(red: red, green: green, blue: blue)
            .overlay(alignment: .bottomLeading) {
                SearchText.label(hex, query: query).font(.system(size: 20, weight: .bold))
                    .foregroundStyle(bright ? Color.black : Color.white)
                    .shadow(color: .black.opacity(bright ? 0 : 0.18), radius: 2, y: 1)
                    .padding(13)
            }
    }
}

private struct FilePreview: View {
    let item: Clip
    let query: String

    var body: some View {
        let match = query.isEmpty ? nil : item.files.first { SearchText.matches($0.path, query: query) }
        let name = (match ?? item.files.first)?.lastPathComponent ?? item.content
        let title = match.map { SearchText.matches(name, query: query) ? name : $0.path } ?? name
        let ext = (name as NSString).pathExtension
        let type = UTType(filenameExtension: ext) ?? .data
        VStack(spacing: 6) {
            if type.conforms(to: .pdf) {
                ZStack {
                    Image(systemName: "doc.fill")
                        .resizable().aspectRatio(contentMode: .fit).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                    Text("PDF").font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Color.red, in: RoundedRectangle(cornerRadius: 4))
                        .offset(y: 10)
                }.frame(maxWidth: 70, maxHeight: 84)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(for: type))
                    .resizable().scaledToFit().frame(maxWidth: 88, maxHeight: 88)
            }
            SearchText.label(SearchText.snippet(title, query: query, context: 4), query: query).font(.system(size: 16, weight: .medium))
                .lineLimit(1).truncationMode(match == nil ? .middle : .tail).layoutPriority(1)
            if item.files.count > 1 {
                Text("共 \(item.files.count) 个文件").font(.caption).foregroundStyle(.secondary).layoutPriority(1)
            }
        }.padding(.horizontal, 8)
    }
}

private struct LinkPreview: View {
    let item: Clip
    let query: String

    var body: some View {
        let url = item.content.trimmingCharacters(in: .whitespacesAndNewlines)
        let host = URL(string: url)?.host ?? "网页"
        VStack(alignment: .leading, spacing: 5) {
            if let preview = item.linkPreview {
                Color.clear.overlay {
                    Image(nsImage: preview).resizable().scaledToFill()
                }.clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(LinearGradient(colors: [.blue.opacity(0.15), .indigo.opacity(0.06)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay {
                        if let data = item.siteIcon, let icon = NSImage(data: data) {
                            Image(nsImage: icon).resizable().scaledToFit().frame(width: 42, height: 42)
                        } else {
                            Image(systemName: "link").font(.system(size: 32)).foregroundStyle(.blue)
                        }
                    }
            }
            VStack(alignment: .leading, spacing: 1) {
                SearchText.label(item.title ?? host, query: query).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                let subtitle = item.title == nil || !query.isEmpty ? url : host
                SearchText.label(SearchText.snippet(subtitle, query: query, context: 5), query: query).font(.system(size: 13)).opacity(0.65).lineLimit(1)
            }.padding(.horizontal, 4).padding(.bottom, 3)
        }
    }
}

private struct TextPreview: View {
    let content: String
    let query: String

    var body: some View {
        let text = SearchText.snippet(content, query: query).trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = text.split(maxSplits: 1, whereSeparator: \.isNewline)
        let firstLine = parts.first.map(String.init) ?? ""
        let unbroken = firstLine.count > 14 && !firstLine.contains(where: \.isWhitespace) && (firstLine.contains("@") || firstLine.contains("/"))
        let shortFirstLine = firstLine.count <= 21 && !unbroken
        VStack(alignment: .leading, spacing: 9) {
            if shortFirstLine, let first = parts.first {
                SearchText.label(String(first), query: query).font(.system(size: 18, weight: .semibold)).lineLimit(2)
                if parts.count > 1 {
                    SearchText.label(String(parts[1]), query: query).font(.system(size: 16)).lineSpacing(7).lineLimit(4)
                }
            } else if unbroken && parts.count == 1 {
                SearchText.label(text, query: query).font(.system(size: 15, weight: .medium)).lineLimit(1)
            } else {
                SearchText.label(text, query: query).font(.system(size: 15)).lineSpacing(4).lineLimit(7)
            }
        }.padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct Tile: View {
    @Environment(\.colorScheme) private var scheme
    private typealias HoverState = State<Bool>
    @HoverState private var hovering = false
    let item: Clip
    let active: Bool
    let pin: () -> Void
    var shortcut: Int? = nil
    var selecting = false
    var mergeNumber: Int?
    var cardHeight: CGFloat = 236
    var dragModel: Controller?
    var query = ""
    var masked = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast
    var groupNames: [String] = []
    var sequencePicker = false

    private var annotation: String? {
        if !query.isEmpty {
            for (label, field) in [("备注", item.memo), ("图片文字", item.recognizedText), ("二维码", item.qrCodes.first { SearchText.matches($0, query: query) })] {
                if let field, SearchText.matches(field, query: query) {
                    return label + " · " + SearchText.snippet(field, query: query, context: 3)
                }
            }
            let metadata = [item.source, item.work ? "工作" : nil,
                            item.star ? "收藏" : nil, item.pinnedAt == nil ? nil : "置顶"].compactMap { $0 } + groupNames
            if let match = metadata.first(where: { SearchText.matches($0, query: query) }) {
                return SearchText.snippet(match, query: query, context: 4)
            }
        }
        if let due = item.expiresAt {
            return "到期 " + due.formatted(date: .numeric, time: .shortened) + (item.memo.map { " · " + $0 } ?? "")
        }
        return item.memo ?? (item.pinnedAt == nil ? nil : "已置顶")
    }

    private var header: some View {
        let name = !masked ? (item.title ?? item.screenshotTitle) : nil
        let label = item.kind == .picture ? name ?? "图片" : (item.canPasteRichText && item.kind == .text ? "富文本" : item.kind.rawValue)
        return HStack(spacing: 5) {
            Group {
                if let icon = item.sourceIcon {
                    Image(nsImage: icon).resizable().scaledToFit()
                } else {
                    Image(systemName: item.kind == .color ? "eyedropper" : item.kind.icon)
                        .font(.system(size: 19)).foregroundStyle(.secondary)
                }
            }
            .frame(width: 25, height: 25).help(item.source)
            SearchText.label(label, query: query)
                .font(.system(size: 14, weight: .semibold)).lineLimit(1).help(label)
            if let shortcut {
                Text("⌘\(shortcut)").font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(active ? Color.accentColor : .secondary)
                    .padding(.horizontal, 4).padding(.vertical, 2)
                    .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 4))
                    .fixedSize()
            }
            Spacer(minLength: 0)
            if sequencePicker {
                queueMarker
            } else if selecting {
                if item.star {
                    Image(systemName: "star.fill").foregroundStyle(.orange)
                }
                if let number = mergeNumber {
                    Text("\(number)").font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white).padding(.horizontal, 4).frame(minWidth: 20, minHeight: 20)
                        .background(Color.accentColor, in: Capsule()).accessibilityLabel("合并顺序 \(number)")
                } else {
                    Image(systemName: active ? "checkmark.circle.fill" : "circle")
                        .font(.title2).foregroundStyle(active ? Color.accentColor : Color.secondary)
                        .accessibilityLabel(active ? "已选中" : "未选中")
                }
            } else if hovering || item.star {
                Button(action: pin) {
                    Image(systemName: item.star ? "star.fill" : "star")
                        .foregroundStyle(item.star ? Color.orange : .secondary)
                        .frame(width: 20, height: 26)
                }.buttonStyle(.plain).help("收藏或取消收藏  ⌘D")
                 .accessibilityLabel(item.star ? "取消收藏" : "收藏")
            }
            if let dragModel, hovering {
                ClipDragHandle(clip: item, model: dragModel).frame(width: 18, height: 22)
            }
            if !sequencePicker && !hovering && !selecting && !(item.isScreenshot && name != nil) {
                ClipTime(time: item.time).font(.system(size: 11)).opacity(0.7).lineLimit(1)
            }
        }
        .padding(.leading, 10).padding(.trailing, 12).frame(height: 41)
    }

    @ViewBuilder private var preview: some View {
        switch item.kind {
        case .picture:
            if let data = item.image, let image = NSImage(data: data) {
                Color.clear.overlay {
                    SearchPicture(image: image, boxes: item.recognition.highlightBoxes(for: query), thumbnail: item.qrCodes.isEmpty)
                }.overlay(alignment: .bottomTrailing) {
                    if item.recognizedText != nil || !item.qrCodes.isEmpty {
                        Image(systemName: item.qrCodes.isEmpty ? "text.viewfinder" : "qrcode")
                            .font(.system(size: 15, weight: .medium)).padding(6)
                            .background(.regularMaterial, in: Circle()).padding(7)
                            .help(item.qrCodes.isEmpty ? "已识别图片文字，按 ⌘↩ 复制" : "已识别二维码，预览后可复制")
                    }
                }.accessibilityLabel(item.content)
            } else {
                Image(systemName: "photo").font(.largeTitle)
            }
        case .color: Swatch(hex: item.content.trimmingCharacters(in: .whitespacesAndNewlines), query: query)
        case .link: LinkPreview(item: item, query: query)
        case .files: FilePreview(item: item, query: query)
        case .text: TextPreview(content: item.content, query: query)
        }
    }

    @ViewBuilder private var cardPreview: some View {
        if masked {
            VStack(spacing: 7) {
                Image(systemName: "eye.slash").font(.title3)
                Text(item.maskReason).font(.callout).lineLimit(1)
            }.foregroundStyle(.secondary)
        } else if sequencePicker && [.text, .link, .files].contains(item.kind) {
            let text = item.title ?? item.files.first?.lastPathComponent ?? item.content
            SearchText.label(SearchText.snippet(text, query: query, context: 8), query: query)
                .font(.system(size: 16, weight: .medium))
                .lineLimit(cardHeight < 115 ? 1 : 2)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            preview
        }
    }

    private var compactCard: some View {
        let caption = masked ? item.maskReason : item.title ?? item.screenshotTitle ?? item.files.first?.lastPathComponent ?? item.content
        let match = query.isEmpty ? caption : SearchText.snippet(caption, query: query, context: 3)
        let excerpt = match.split(whereSeparator: \.isNewline).first.map(String.init) ?? item.kind.rawValue
        return HStack(spacing: 8) {
            Image(systemName: item.kind.icon).foregroundStyle(.secondary).frame(width: 16)
            VStack(alignment: .leading, spacing: 4) {
                SearchText.label(excerpt, query: query).font(.system(size: 14, weight: .medium)).lineLimit(1)
                if cardHeight >= 65 {
                    Text(item.source.isEmpty ? item.kind.rawValue : item.source)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if sequencePicker {
                queueMarker
            } else if let number = mergeNumber ?? shortcut {
                Text(mergeNumber == nil ? "⌘\(number)" : String(number))
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary).fixedSize()
            }
        }.padding(.horizontal, 10)
    }

    private var queueMarker: some View {
        Group {
            if let mergeNumber {
                Text(String(mergeNumber)).monospacedDigit()
            } else {
                Image(systemName: "plus").accessibilityHidden(true)
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(active ? Color.accentColor : .secondary)
        .frame(minWidth: 16)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Group {
            if cardHeight < 118 {
                compactCard.modifier(InternalCardDrag(clip: item, enabled: dragModel != nil))
            } else {
                VStack(spacing: 0) {
                    header
                        .layoutPriority(1)
                    if !masked, !sequencePicker, let annotation {
                        HStack(spacing: 5) {
                            if item.pinnedAt != nil { Image(systemName: "pin.fill").foregroundStyle(Color.accentColor) }
                            SearchText.label(annotation, query: query).lineLimit(1).help(annotation)
                            Spacer(minLength: 0)
                        }.font(.callout).padding(.horizontal, 13).padding(.bottom, 6)
                    }
                    if item.kind != .picture { Divider().padding(.horizontal, 12).opacity(0.33) }
                    cardPreview.frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .padding(item.kind == .picture ? 4 : 6)
                        .overlay(alignment: .bottomTrailing) {
                            if !masked && item.canPasteRichText && item.companionImage != nil {
                                Label("图文", systemImage: "photo").font(.caption).padding(5)
                                    .background(.regularMaterial, in: Capsule()).padding(6)
                            }
                        }
                        .modifier(InternalCardDrag(clip: item, enabled: dragModel != nil))
                }
            }
        }
        .frame(width: 224, height: cardHeight)
        .foregroundStyle(scheme == .dark ? Color(white: 0.96) : Color(red: 0.06, green: 0.07, blue: 0.11))
        .background {
            let fill = scheme == .dark ? Color(white: 0.17) : Color.white
            shape.fill(fill.opacity(solid || contrast == .increased ? 1 : active ? 0.94 : hovering ? 0.88 : 0.73))
                .animation(still ? nil : .easeOut(duration: 0.13), value: hovering)
                .animation(still ? nil : .easeOut(duration: 0.13), value: active)
        }
        .clipShape(shape)
        .compositingGroup()
        .shadow(color: active ? Color.accentColor.opacity(0.15) : Color.black.opacity(hovering ? 0.105 : 0.055),
                radius: active || hovering ? 4 : 2, y: 2)
        .overlay {
            let edge = contrast == .increased ? Color.primary.opacity(0.6) : Color.white.opacity(scheme == .dark ? 0.14 : 0.65)
            shape.strokeBorder(active ? Color.accentColor : edge, lineWidth: active ? (contrast == .increased ? 2.5 : 1.5) : 0.75)
                .animation(still ? nil : .easeOut(duration: 0.12), value: active)
                .allowsHitTesting(false)
        }
        .onHover { hovering = $0 }
        .help(sequencePicker ? (active ? "点击从顺序队列移出" : "点击加入顺序队列")
              : "\(item.source) · \(item.kind.rawValue)\(item.work ? " · 工作" : "")\n空格预览，双击使用，拖到收藏或分组，右键查看更多操作")
    }
}
