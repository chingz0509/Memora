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
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/prompt-flow/\(name).png"))
    }

    @MainActor static func main() throws {
        _ = NSApplication.shared
        let m = Controller()
        m.demo = false
        m.recording = true
        m.shortcut = true
        m.captureKeyAvailable = true
        m.history = History()
        let pieces = Prompts.lines.map { Clip.plain($0, from: "备忘录") }
        for piece in pieces { m.history.insert(piece) }
        precondition(m.timer == nil && m.visible.map(\.content) == Prompts.lines.reversed())
        for i in 0...3 {
            if i > 0 { m.click(pieces[i-1], modifiers: .command) }
            precondition(m.markedIDs.count == i)
            try save(Shelf(model: m), "state\(i)", 728, 324)
        }
        precondition(m.mergedText() == Prompts.lines.joined(separator:"\n"))
        print("Verified click order and merged text")
    }
}
