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
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/paste-back/\(name).png"))
    }


    // A fictional pickup notice and destination form. Only the isolated board below is used.
    static var slip: some View {
        HStack(spacing:22) {
            Image(systemName: "shippingbox.fill").font(.system(size:54)).foregroundStyle(Color.orange)
            VStack(alignment:.leading,spacing:12) {
                Text("取件通知").font(.system(size:18,weight:.medium)).foregroundStyle(.secondary)
                Text("月亮路 18 号").font(.system(size:35,weight:.bold))
                Text("一楼前台，晚上八点前。").font(.system(size:21))
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity).background(Color(red:1,green:0.986,blue:0.94))
    }
    static func form(_ value:String) -> some View {
        VStack(alignment:.leading,spacing:22) {
            HStack(spacing:8) {
                ForEach([Color(red:1,green:0.37,blue:0.33), Color.orange,Color.green],id:\.self){color in Circle().fill(color).frame(width:12,height:12)}
                Spacer()
            }.overlay { Text("收货信息").font(.system(size:16,weight:.semibold)) }
            Divider()
            HStack(spacing:18) {
                Text("收货地址").font(.system(size:18,weight:.medium))
                HStack(spacing:0) {
                    Text(value).font(.system(size:23,weight:.medium))
                    Rectangle().fill(.blue).frame(width:1.5,height:26)
                    Spacer(minLength:1)
                }.padding(.horizontal,14).frame(height:55).background(.white,in:RoundedRectangle(cornerRadius:10))
                .overlay {RoundedRectangle(cornerRadius:10).stroke(Color.blue.opacity(0.85),lineWidth:2.5)}
            }
            HStack(spacing:18) {
                Text("手机号码").font(.system(size:18,weight:.medium))
                Text("请输入手机号").font(.system(size:18)).foregroundStyle(.tertiary).padding(.horizontal,14).frame(maxWidth:.infinity,minHeight:53,alignment:.leading)
                .background(.white,in:RoundedRectangle(cornerRadius:10))
                .overlay{RoundedRectangle(cornerRadius:10).stroke(.black.opacity(0.13),lineWidth:1)}
            }
        }.padding(.horizontal,26).frame(maxWidth:.infinity,maxHeight:.infinity)
        .background(Color(white:0.975),in:RoundedRectangle(cornerRadius:19))
    }
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let board = NSPasteboard.withUniqueName()
        defer {board.releaseGlobally()}
        let m=Controller()
        m.pasteboard=board
        m.panel=Tray(contentRect:.zero,styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        m.demo=false
        m.history=History()
        m.recording=true
        m.prefs.paste=false
        m.prefs.storage = .session
        m.shortcut=true
        m.captureKeyAvailable=true
        precondition(m.timer == nil)
        try save(slip,"slip",394,208)
        let data=try Data(contentsOf:URL(fileURLWithPath:"build/paste-back/slip.png"))
        var photo = Clip(kind:.picture,content:"区域截图",image:data,source:"区域截图")
        photo.recognition=LocalOCR.recognize(data)
        print(photo.recognizedText ?? "No OCR")
        precondition(!photo.recognition.highlightBoxes(for:"月亮路").isEmpty)
        m.history.insert(photo)
        let address=Clip.plain("月亮路 18 号",from:"备忘录")
        let phone=Clip.plain("138 0000 0000",from:"备忘录")
        for clip in [address,phone] {
            precondition(Clipboard.write(clip, to: board))
            m.history.insert(clip)
            m.lastChange=board.changeCount
            if clip.id == address.id {try save(Shelf(model:m),"first",524,338)}
        }
        try save(form(""),"blank",494,252)
        try save(form(board.string(forType:.string)!),"wrong",494,252)
        m.chooseNumber(1)
        precondition(board.string(forType:.string)==address.content)
        print("Previous item:",board.string(forType:.string)!)
        try save(form(board.string(forType:.string)!),"right",494,252)
        func panel(_ key:String) throws {try save(Shelf(model:m),key,524,338)}
        try panel("start")
        for (i,value) in ["北门见","一杯冰拿铁","打印两份","取件码 5062","让前台代收","周五下午三点"].enumerated() {
            m.history.insert(.plain(value,from:"备忘录"))
            try panel("extra\(i)")
        }
        for (i,q) in ["月","月亮","月亮路"].enumerated(){
            m.query=q
            m.index=0
            print(q,m.visible.count)
            try panel("query\(i)")
        }
        precondition(m.visible.count == 2)
        m.select(m.visible.firstIndex(where:{$0.id==photo.id})!)
        try panel("selected")
        try save(ClipPreview(model:m,clip:photo).background(Color(white:0.986)).clipShape(RoundedRectangle(cornerRadius:18)), "preview",490,518)
        m.copyRecognizedText(photo)
        let result=board.string(forType:.string)!
        precondition(result==photo.recognizedText)
        print("Copied:",result)
        try result.write(toFile:"build/paste-back/result.txt",atomically:true,encoding:.utf8)
    }
}
