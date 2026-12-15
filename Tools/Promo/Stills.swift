import SwiftUI

// Compile with -D PREVIEW. Render controlled demo states without clipboard access.
@main struct Stills {
    @MainActor static func save<V: View>(_ view: V, _ name: String, _ width: CGFloat, _ height: CGFloat, dark: Bool = false) throws {
        let root = view.frame(width: width, height: height)
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .environment(\.colorScheme, dark ? .dark : .light)
        let host = NSHostingView(rootView: root)
        host.frame = NSRect(x: 0, y: 0, width: width, height: height)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/promo/\(name).png"))
    }

    @MainActor static func main() throws {
        _ = NSApplication.shared
        let model = Controller()
        var clips = model.visible
        clips[1].star = false
        clips[2].linkPreview = nil
        clips[2].title = nil
        clips[4].work = false
        let now = Date()
        for (index, i) in [0,3,1,2,4].enumerated() { clips[i].time = now.addingTimeInterval(-Double(index * 60)) }
        model.history = History()
        for i in [4,2,1,3,0] {
            model.history.insert(clips[i])
        }
        model.demo = false
        model.recording = true
        model.shortcut = true
        precondition(model.timer == nil)
        for (i,clip) in clips.enumerated() {
            try save(Tile(item: clip, active: false, pin: {}), "c\(i)", 224, 236)
            try save(Tile(item: clip, active: false, pin: {}), "d\(i)", 224, 236, dark: true)
        }
        try save(Shelf(model: model), "history", 800, 324)
        try save(Shelf(model: model), "wide", 1190, 324)
        try save(Shelf(model: model), "night", 1190, 324, dark: true)
        model.query = "东"
        try save(Shelf(model: model), "search1", 800, 324)
        model.query = "东京"
        try save(Shelf(model: model), "search2", 800, 324)
        model.favorite(model.selected!)
        try save(Shelf(model: model), "star", 800, 324)
        model.tab = .favorites
        model.query = ""
        try save(Shelf(model: model), "fav", 800, 324)
        try save(Tile(item: model.selected!, active: true, pin: {}), "picked", 224, 236)
    }
}
