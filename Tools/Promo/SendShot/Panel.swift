import SwiftUI
import WebKit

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
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/send-shot/\(name).png"))
    }


    static let dir="build/send-shot/"
    @MainActor static func saveImage(_ im:NSImage,_ key:String, _ w:Int=160,_ h:Int=160)throws{
        let bmp=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bmp)
        NSGraphicsContext.current?.imageInterpolation = .high
        im.draw(in:.init(x:0,y:0,width:w,height:h))
        NSGraphicsContext.restoreGraphicsState()
        try bmp.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:dir+key+".png"))
    }
    @MainActor static func travel() async throws -> Data {
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let web=WKWebView(frame:.init(x:0,y:0,width:510,height:440),configuration:config)
        let win=NSWindow(contentRect:web.frame,styleMask:[.borderless],backing:.buffered,defer:false)
        win.contentView=web
        let page=try String(contentsOfFile:"Tools/Promo/SendShot/Route.html",encoding:.utf8)
        let image=try Data(contentsOf:URL(fileURLWithPath:"Resources/Enoden.png")).base64EncodedString()
        web.loadHTMLString(page.replacingOccurrences(of:"INSERT_IMAGE",with:image),baseURL:nil)
        for _ in 0..<200 {
            try await Task.sleep(nanoseconds:100_000_000)
            if !web.isLoading, (try? await web.evaluateJavaScript("document.images[0].naturalWidth")) as? Int ?? 0 > 0 {break}
        }
        let shot=WKSnapshotConfiguration()
        shot.snapshotWidth=1020
        let photo=try await web.takeSnapshot(configuration:shot)
        try saveImage(photo,"web",1020,880)
        let cg=NSBitmapImageRep(data:try Data(contentsOf:URL(fileURLWithPath:dir+"web.png")))!.cgImage!
        let region=cg.cropping(to:.init(x:30,y:112,width:960,height:650))!
        let data=NSBitmapImageRep(cgImage:region).representation(using:.png,properties:[:])!
        try data.write(to:URL(fileURLWithPath:dir+"region.png"))
        return data
    }
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let apps=["finder":"/System/Library/CoreServices/Finder.app","safari":"/Applications/Safari.app","chat":"/Applications/WeChat.app","notes":"/System/Applications/Notes.app","photos":"/System/Applications/Photos.app","mail":"/System/Applications/Mail.app","settings":"/System/Applications/System Settings.app","folder":"/System/Library","memora":"/Applications/Memora.app"]
        for (file,path) in apps {try saveImage(NSWorkspace.shared.icon(forFile:path),file)}
        let bytes=try await travel()
        let board=NSPasteboard.withUniqueName()
        defer{board.releaseGlobally()}
        let m=Controller()
        m.pasteboard=board
        m.panel=Tray(contentRect:.init(x:0,y:0,width:540,height:324),styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        m.prefs.storage = .session
        m.shortcut=true
        m.captureKeyAvailable=true
        precondition(m.timer == nil && m.prefs.storage == .session)
        func panel(_ name:String,_ width:CGFloat=529) throws {
            try save(Shelf(model:m),name,width,324)
        }
        try panel("first",590)
        m.demo=false
        m.recording=true
        m.history=History()
        for file in ["Resources/Fuji.png","Tools/Promo/CatNotes/Inputs/note.png"] {
            let data=try Data(contentsOf:URL(fileURLWithPath:file))
            var clip=Clip(kind:.picture,content:"区域截图",image:data,source:"区域截图")
            clip.recognition = .finished("")
            m.history.insert(clip)
        }
        try panel("before")
        let last=board.changeCount
        board.clearContents()
        precondition(board.setData(bytes,forType:.png))
        let message=m.finishScreenshot(after:last,allowed:true)
        print(message ?? "No capture")
        precondition(message=="截图已复制 · 已加入历史")
        let id=m.selected!.id
        let receive=NSImage(pasteboard:board)!
        try saveImage(receive,"pasted",960,650)
        for _ in 0..<1600 where m.recognizing {try await Task.sleep(nanoseconds:50_000_000)}
        guard let shot=m.selected, shot.id==id,shot.kind == .picture else{throw DemoError.noShot}
        print("OCR:",shot.recognizedText ?? "No words")
        try panel("history")
        try panel("wide",690)
        try save(ClipPreview(model:m,clip:shot).background(Color(white:0.985)).clipShape(RoundedRectangle(cornerRadius:17)),"preview",542,565)
        precondition(m.choose(shot,copyOnly:true))
        let again=NSImage(pasteboard:board)!
        try saveImage(again,"again",960,650)
        let a=try Data(contentsOf:URL(fileURLWithPath:dir+"pasted.png"))
        let b=try Data(contentsOf:URL(fileURLWithPath:dir+"again.png"))
        guard a == b else {throw DemoError.different}
        try message!.write(toFile:dir+"toast.txt",atomically:true,encoding:.utf8)
        print("Verified picture round trip and SwiftUI shelf.")
    }
    enum DemoError:Error{case noShot,different}
}
