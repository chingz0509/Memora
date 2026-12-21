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
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil, pixelsWide:Int(width)*2, pixelsHigh:Int(height)*2, bitsPerSample:8, samplesPerPixel:4, hasAlpha:true, isPlanar:false, colorSpaceName:.deviceRGB, bytesPerRow:0,bitsPerPixel:0)!
        bitmap.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/screen-search/\(name).png"))
    }


    @MainActor static func main() throws {
        _ = NSApplication.shared
        let model = Controller()
        model.demo = false
        model.history = History()
        model.shortcut = true
        model.captureKeyAvailable = true
        model.recording = true
        var target: UUID?
        for name in ["green","blue","red"] {
            let data = try Data(contentsOf:URL(fileURLWithPath:"build/screen-search/" + name + ".png"))
            var clip = Clip(kind:.picture, content:"区域截图", image:data, source:"区域截图")
            clip.recognition = LocalOCR.recognize(data)
            print(name,clip.recognition)
            if name == "blue" { target = clip.id }
            model.history.insert(clip)
        }
        guard model.timer == nil, model.visible.count == 3 else {throw RenderError.fixture}
        try save(Shelf(model:model),"all",730,324)
        model.query = "天台"
        guard model.visible.count == 1, model.selected?.id == target,
              let result = model.selected?.recognizedText, result.contains("19:30") || result.contains("19：30") else {
            throw RenderError.recognition
        }
        try save(Shelf(model:model),"found",445,324)
        try save(ClipPreview(model:model, clip:model.selected!).background(Color.white),"preview",530,514)
        print("Verified screenshot OCR, query and showtime")
    }
    enum RenderError:Error { case fixture, recognition }
}
