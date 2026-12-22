import SwiftUI
import ImageIO

struct ClipDetails: View {
    @ObservedObject var model: Controller
    let clip: Clip
    private typealias FileInfo = State<[URL: String]>
    @FileInfo private var info: [URL: String] = [:]

    nonisolated static func bytes(_ size: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    nonisolated static func fileInfo(_ url: URL) -> String {
        guard let attributes = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey]) else {
            return "文件不存在或无法访问"
        }
        if attributes.isDirectory == true { return "文件夹" }
        return attributes.fileSize.map(bytes) ?? "大小未知"
    }

    static func dimensions(_ data: Data) -> String? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let attributes = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = attributes[kCGImagePropertyPixelWidth] as? Int,
              let height = attributes[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return "\(width) × \(height) 像素"
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(label).foregroundStyle(.secondary).frame(width: 72, alignment: .trailing)
            let text = SearchText.label(value, query: model.matchQuery)
                .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            if model.demo { text } else { text.textSelection(.enabled) }
        }
    }

    @ViewBuilder private var properties: some View {
        switch clip.kind {
        case .text, .link, .color:
            let lines = clip.content.reduce(into: 1) { if $1.isNewline { $0 += 1 } }
            row("文本统计", "\(clip.content.count) 个字符 · \(lines) 行")
            if clip.canPasteRichText {
                let formats = ["纯文本", clip.rtf == nil ? nil : "RTF", clip.html == nil ? nil : "HTML"].compactMap { $0 }
                row("可用格式", formats.joined(separator: " · "))
            } else if clip.hasFormatting {
                row("复制方式", "这条旧记录会按纯文本复制。")
            }
            if clip.canPasteRichText, let data = clip.companionImage { row("附带图片", (Self.dimensions(data) ?? "未知") + " · " + Self.bytes(data.count)) }
            if let title = clip.title { row("标题", title) }
            if clip.kind == .link || clip.kind == .color { row("内容", clip.content) }
        case .picture:
            if let name = clip.screenshotTitle { row("截图名称", name) }
            if !clip.qrCodes.isEmpty { row("二维码", "\(clip.qrCodes.count) 个") }
            if let data = clip.image {
                row("图片尺寸", Self.dimensions(data) ?? "未知")
                row("图片大小", Self.bytes(data.count))
            }
            if let text = clip.recognizedText { row("识别文字", "\(text.count) 个字符") }
        case .files:
            row("文件数量", "\(clip.files.count) 项 · 仅保存路径")
            ForEach(clip.files.indices, id: \.self) { index in
                let url = clip.files[index]
                row("路径 \(index + 1)", url.path)
                row("原文件", info[url] ?? "正在读取…")
            }
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Label("内容详情", systemImage: clip.kind.icon).font(.headline)
                Spacer()
                Button("完成") { model.detailTarget = nil }.keyboardShortcut(.cancelAction)
            }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    row("来源应用", clip.source.isEmpty ? "未知来源" : clip.source)
                    row("复制时间", clip.time.formatted(date: .abbreviated, time: .standard))
                    row("类型", clip.kind.rawValue)
                    if let expiry = clip.expiresAt { row("到期删除", expiry.formatted(date: .abbreviated, time: .shortened)) }
                    row("历史占用", Self.bytes(clip.size))
                    if let parts = clip.parts { row("组合内容", "\(parts.count) 项，按原顺序复制") }
                    if clip.formatLimited == true { row("格式限制", "部分格式超过 2 MiB 或无法读取，已保留可用内容") }
                    if !model.masksPreview(clip) {
                        if let label = clip.linkLabel { row("原始文字", label) }
                        if let memo = clip.memo { row("备注", memo) }
                    }
                    let names = model.groups.filter { clip.groupIDs?.contains($0.id) == true }.map(\.name)
                    if !names.isEmpty { row("分组", names.joined(separator: "、")) }
                    Divider()
                    if model.masksPreview(clip) {
                        row("内容", "预览已隐藏，可在预览中临时显示")
                    } else { properties }
                }.padding(.trailing, 10)
            }
            Text("历史占用按内容、格式、备注和路径估算，不含原文件。")
                .font(.callout).foregroundStyle(.secondary)
        }
        .padding(20).frame(width: 408, height: 354)
        .task(id: clip.id) {
            for url in clip.files where !model.demo {
                guard !Task.isCancelled else { return }
                let value = await Task.detached(priority: .utility) { Self.fileInfo(url) }.value
                if !Task.isCancelled { info[url] = value }
            }
        }
    }
}
