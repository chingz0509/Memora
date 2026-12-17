import AppKit
import LinkPresentation
import UniformTypeIdentifiers

@MainActor extension Controller {
    // Only the explicit, confirmed per-link command can initiate a network request.
    func fetchLink(_ clip: Clip) {
        guard !demo, !locked, !interfaceLocked, let url = clip.webURL, !clip.expired,
              url.user == nil, url.password == nil,
              history.clips.contains(where: { $0.id == clip.id && $0.content == clip.content }),
              fetchingLinks.insert(clip.id).inserted else { note = "无法读取此链接"; return }
        Task {
            defer { fetchingLinks.remove(clip.id) }
            let provider = LPMetadataProvider()
            provider.timeout = 12
            do {
                let metadata = try await provider.startFetchingMetadata(for: url)
                var icon: Data?
                if let source = metadata.iconProvider, let data = await iconData(source),
                   data.count <= 2_097_152, let image = NSImage(data: data) {
                    let size = NSSize(width: 64, height: 64)
                    let thumb = NSImage(size: size)
                    thumb.lockFocus()
                    image.draw(in: NSRect(origin: .zero, size: size))
                    thumb.unlockFocus()
                    if let bytes = thumb.tiffRepresentation {
                        icon = NSBitmapImageRep(data: bytes)?.representation(using: .png, properties: [:])
                    }
                }
                applyLinkMetadata(clip, title: metadata.title, icon: icon)
            } catch { note = "网页信息获取失败，原链接已保留" }
        }
    }

    private func iconData(_ source: NSItemProvider) async -> Data? {
        guard let type = source.registeredTypeIdentifiers.first(where: { UTType($0)?.conforms(to: .image) == true }) else { return nil }
        return await withCheckedContinuation { result in
            source.loadDataRepresentation(forTypeIdentifier: type) { data, _ in
                result.resume(returning: data)
            }
        }
    }

    func applyLinkMetadata(_ clip: Clip, title: String?, icon: Data?) {
        guard !demo, !locked, !interfaceLocked,
              let i = history.clips.firstIndex(where: {
                  $0.id == clip.id && $0.time == clip.time && $0.content == clip.content && !$0.expired
              }) else { return }
        var items = history.clips
        if let title, !title.isEmpty { items[i].title = String(title.prefix(256)) }
        if let icon, icon.count <= 131072 { items[i].siteIcon = icon }
        guard items[i].title != nil || items[i].siteIcon != nil else { note = "网站未提供标题或图标"; return }
        let previous = selected?.id
        guard history.replaceExactly(items) else { note = "空间不足，原链接已保留"; return }
        refreshResults(keeping: previous)
        persistHistory()
        note = "已更新网页信息"
    }
}
