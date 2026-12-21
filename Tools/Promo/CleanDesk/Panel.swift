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
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/clean-desk/\(name).png"))
    }


    // Supply a fixture at the point where screencapture -c would return. The capture
    // handler, OCR, search, preview and copy action are from the v0.6.9 release.
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let board=NSPasteboard.withUniqueName()
        defer{board.releaseGlobally()}
        let m=Controller()
        m.pasteboard=board
        m.panel=Tray(contentRect:.init(x:0,y:0,width:540,height:324),styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        m.prefs.storage = .session
        m.history=History()
        m.demo=false
        m.recording=true
        m.shortcut=true
        m.captureKeyAvailable=true
        precondition(m.timer==nil && m.prefs.storage == .session)
        for file in ["Resources/Enoden.png","Tools/Promo/CatNotes/Inputs/note.png"] {
            let data=try Data(contentsOf:URL(fileURLWithPath:file))
            m.history.insert(Clip(kind:.picture,content:"区域截图",image:data,source:"区域截图"))
        }
        func panel(_ name:String,_ width:CGFloat=532) throws {
            try save(Shelf(model:m),name,width,324)
        }
        try panel("before",690)
        let bytes=try Data(contentsOf: URL(fileURLWithPath:"build/rooftop/poster.png"))
        let last=board.changeCount
        board.clearContents()
        precondition(board.setData(bytes,forType:.png))
        let message=m.finishScreenshot(after:last,allowed:true)
        print(message ?? "No screenshot")
        precondition(message=="截图已复制 · 已加入历史")
        let clipID=m.selected!.id
        try panel("captured")
        for _ in 0..<1200 where m.recognizing {try await Task.sleep(nanoseconds:50_000_000)}
        precondition(m.selected?.id==clipID)
        print(m.selected?.recognizedText ?? "No OCR")
        try panel("ready")
        m.history.insert(.plain("周六一起去吗？",from:"备忘录"))
        m.history.insert(.plain("#FA6443",from:"调色板"))
        try panel("history")
        for (i,q) in ["天","天台"].enumerated(){
            m.query=q
            m.index=0
            try panel("search\(i)")
        }
        guard let shot=m.selected, m.visible.count==1,shot.id==clipID,
              let words=shot.recognizedText,words.contains("白塔书店"),words.contains("19") else { throw DemoError.noMatch }
        try panel("compact",416)
        try save(ClipPreview(model:m,clip:shot).background(Color(white:0.985)).clipShape(RoundedRectangle(cornerRadius:17)), "preview",548,605)
        m.copyRecognizedText(shot)
        guard let result=board.string(forType:.string),result==words else{throw DemoError.copy}
        print("Verified private board copy:",result)
        try result.write(toFile:"build/clean-desk/result.txt",atomically:true,encoding:.utf8)
        try message!.write(toFile:"build/clean-desk/toast.txt",atomically:true,encoding:.utf8)
    }
    enum DemoError:Error{case noMatch,copy}
}
