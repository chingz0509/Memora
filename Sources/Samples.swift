import AppKit

enum Samples {
    private static func resource(_ name: String) -> URL? {
        #if PREVIEW
        return URL(fileURLWithPath: "Resources/\(name).png")
        #else
        return Bundle.main.url(forResource: name, withExtension: "png")
        #endif
    }

    static func history() -> History {
        let photo = resource("Fuji").flatMap { try? Data(contentsOf: $0) }
        let train = resource("Enoden").flatMap { NSImage(contentsOf: $0) }
        let clips = [
            Clip(kind: .picture, content: "富士山 · 河口湖", image: photo, source: "照片"),
            Clip.plain("东京旅行清单\n01  富士山日出\n02  镰仓海岸", from: "备忘录"),
            Clip(kind: .link, content: "https://japan.travel/", source: "Safari", linkPreview: train, title: "Visit Japan"),
            Clip.plain("#FF795E", from: "数码测色计"),
            Clip(kind: .files, content: "行程计划.pdf", source: "访达")
        ]
        let apps = ["com.apple.Photos", "com.apple.Notes", "com.apple.Safari", "com.apple.DigitalColorMeter", "com.apple.finder"]
        let minutes = [0, 2, 5, 8, 12]
        let now = Date()
        var history = History()
        for (i, var clip) in clips.enumerated().reversed() {
            clip.time = now.addingTimeInterval(-Double(minutes[i] * 60))
            clip.star = i == 1
            clip.work = i == 4
            if clip.kind != .color, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: apps[i]) {
                clip.sourceIcon = NSWorkspace.shared.icon(forFile: url.path)
            }
            history.insert(clip)
        }
        return history
    }
}
