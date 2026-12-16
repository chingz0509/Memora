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

    var body: some View {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        let red = Double(value >> 16) / 255
        let green = Double(value >> 8 & 255) / 255
        let blue = Double(value & 255) / 255
        let bright = red * 0.2126 + green * 0.7152 + blue * 0.0722 > 0.68
        Color(red: red, green: green, blue: blue)
            .overlay(alignment: .bottomLeading) {
                Text(hex).font(.system(size: 20, weight: .bold))
                    .foregroundStyle(bright ? Color.black : Color.white)
                    .shadow(color: .black.opacity(bright ? 0 : 0.18), radius: 2, y: 1)
                    .padding(13)
            }
    }
}

private struct FilePreview: View {
    let item: Clip

    var body: some View {
        let name = item.files.first?.lastPathComponent ?? item.content
        let ext = (name as NSString).pathExtension
        let type = UTType(filenameExtension: ext) ?? .data
        VStack(spacing: 12) {
            if type.conforms(to: .pdf) {
                ZStack {
                    Image(systemName: "doc.fill")
                        .resizable().aspectRatio(contentMode: .fit).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                    Text("PDF").font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Color.red, in: RoundedRectangle(cornerRadius: 4))
                        .offset(y: 10)
                }.frame(width: 78, height: 94)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(for: type))
                    .resizable().scaledToFit().frame(width: 100, height: 100)
            }
            Text(name).font(.system(size: 16, weight: .medium))
                .lineLimit(1).truncationMode(.middle)
            if item.files.count > 1 {
                Text("共 \(item.files.count) 个文件").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.horizontal, 8)
    }
}

private struct LinkPreview: View {
    let item: Clip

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
                    .overlay { Image(systemName: "link").font(.system(size: 32)).foregroundStyle(.blue) }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title ?? host).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                Text(item.title == nil ? url : host).font(.system(size: 13)).opacity(0.65).lineLimit(1)
            }.padding(.horizontal, 4).padding(.bottom, 3)
        }
    }
}

private struct TextPreview: View {
    let content: String

    var body: some View {
        let text = String(content.prefix(400)).trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = text.split(maxSplits: 1, whereSeparator: \.isNewline)
        let shortFirstLine = (parts.first?.count ?? 0) <= 21
        VStack(alignment: .leading, spacing: 14) {
            if shortFirstLine, let first = parts.first {
                Text(String(first)).font(.system(size: 21, weight: .bold)).lineLimit(2)
                if parts.count > 1 {
                    Text(String(parts[1])).font(.system(size: 16)).lineSpacing(7).lineLimit(4)
                }
            } else {
                Text(text).font(.system(size: 15)).lineSpacing(4).lineLimit(7)
            }
        }.padding(10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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

    private var header: some View {
        HStack(spacing: 6) {
            Group {
                if let icon = item.sourceIcon {
                    Image(nsImage: icon).resizable().scaledToFit()
                } else {
                    Image(systemName: item.kind == .color ? "eyedropper" : item.kind.icon)
                        .font(.system(size: 19)).foregroundStyle(.secondary)
                }
            }
            .frame(width: 30, height: 30).help(item.source)
            Text(item.hasFormatting && item.kind == .text ? "富文本" : item.kind.rawValue)
                .font(.system(size: 16, weight: .semibold)).lineLimit(1)
            if let shortcut {
                Text("⌘\(shortcut)").font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(active ? Color.accentColor : .secondary)
                    .padding(.horizontal, 4).padding(.vertical, 2)
                    .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 4))
                    .fixedSize()
            }
            Spacer(minLength: 0)
            if selecting {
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
            ClipTime(time: item.time).font(.system(size: 12)).opacity(0.63).lineLimit(1)
        }
        .padding(.leading, 10).padding(.trailing, 14).frame(height: 48)
    }

    @ViewBuilder private var preview: some View {
        switch item.kind {
        case .picture:
            if let data = item.image, let image = NSImage(data: data) {
                Color.clear.overlay {
                    Image(nsImage: image).resizable().scaledToFill()
                }.overlay(alignment: .bottomTrailing) {
                    if item.recognizedText != nil {
                        Image(systemName: "text.viewfinder")
                            .font(.system(size: 15, weight: .medium)).padding(6)
                            .background(.regularMaterial, in: Circle()).padding(7)
                            .help("已识别图片文字，按空格查看")
                    }
                }.accessibilityLabel(item.content)
            } else {
                Image(systemName: "photo").font(.largeTitle)
            }
        case .color: Swatch(hex: item.content.trimmingCharacters(in: .whitespacesAndNewlines))
        case .link: LinkPreview(item: item)
        case .files: FilePreview(item: item)
        case .text: TextPreview(content: item.content)
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(spacing: 0) {
            header
            if item.pinnedAt != nil || item.memo != nil {
                HStack(spacing: 5) {
                    if item.pinnedAt != nil { Image(systemName: "pin.fill").foregroundStyle(Color.accentColor) }
                    Text(item.memo ?? "已置顶").lineLimit(1).help(item.memo ?? "已置顶")
                    Spacer(minLength: 0)
                }.font(.callout).padding(.horizontal, 13).padding(.bottom, 6)
            }
            Divider().padding(.horizontal, 10).opacity(0.45)
            preview.frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(7)
        }
        .frame(width: 224, height: cardHeight)
        .foregroundStyle(scheme == .dark ? Color(white: 0.96) : Color(red: 0.06, green: 0.07, blue: 0.11))
        .background(scheme == .dark ? Color(white: 0.18).opacity(0.96) : Color.white.opacity(0.93), in: shape)
        .compositingGroup()
        .shadow(color: active ? Color.blue.opacity(0.17) : .black.opacity(0.065), radius: active ? 5 : 3, y: 2)
        .overlay(shape.strokeBorder(active ? Color.blue : Color.primary.opacity(hovering ? 0.23 : 0.09),
                                    lineWidth: active ? 2.5 : 1))
        .onHover { hovering = $0 }
        .help("\(item.source) · \(item.kind.rawValue)\(item.work ? " · 工作" : "")\n空格预览，双击使用，右键查看更多操作")
    }
}
