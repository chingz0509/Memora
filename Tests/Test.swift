import AppKit
@main struct Test {
    static func main() {
        var history = History()
        let s = Clip.plain("一段内容",from:"备忘录")
        let u = Clip.plain("https://EXAMPLE.org",from:"Safari")
        let c = Clip.plain("#FF00FA",from:"颜色")
        precondition(s.kind == .text && u.kind == .link && c.kind == .color)
        precondition(Clip.plain("https://example.org 后续内容",from:"Safari").kind == .text)
        history.insert(s)
        history.toggle(s.id)
        history.toggleWork(s.id)
        history.insert(u)
        history.insert(c)
        history.insert(.plain(s.content,from:"Test"))
        precondition(history.clips.count == 3 && history.clips[0].star)
        precondition(history.search("内容 test",tab: .favorites).count == 1)
        precondition(history.search("链接 example",tab: .history).count == 1)
        precondition(history.search("Safari",tab: .favorites).isEmpty)
        precondition(history.search("内容", tab: .work).count == 1)
        history.toggleWork(history.clips[0].id)
        precondition(history.search("", tab: .work).isEmpty)
        history.remove(c.id)
        precondition(history.clips.count == 2)
        for i in 0..<120 { history.insert(.plain("test \(i)",from:"Test")) }
        precondition(history.clips.count == 100 && history.clips.last!.star)
        precondition(!Clip.allowed(types:["org.nspasteboard.ConcealedType"],app:"x"))
        precondition(!Clip.allowed(types:["public.plain-text"],app:"com.agilebits.onepassword"))
        precondition(Clip.allowed(types:["public.plain-text"],app:"com.apple.Safari"))
        var pictures = History()
        let image = Clip(kind: .picture, content: "mock", image: Data([1]), source: "相机")
        var result = image
        result.recognition = .finished("MEMORA 东京旅行")
        result.star = true
        pictures.insert(result)
        pictures.insert(image)
        precondition(pictures.clips.count == 1 && result.identity == image.identity)
        precondition(pictures.search("相机 图片 memora 东京", tab: .favorites).count == 1)
        precondition(pictures.search("东京", tab: .work).isEmpty)
        print("History tests passed")
        if CommandLine.arguments.contains("--private-board") {
            let board = NSPasteboard.withUniqueName()
            defer {board.releaseGlobally()}
            let png = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:2,pixelsHigh:2,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            png.bitmapData?.initialize(repeating: 255, count: png.bytesPerRow * 2)
            let photo = Clip(kind:.picture,content:"2 × 2",image:png.representation(using:.png,properties:[:])!)
            let file = Clip(kind:.files,content:"Test.swift",files:[URL(fileURLWithPath:#filePath).standardizedFileURL])
            for clip in [u,c,s,photo,file] {
                guard clip.write(board), let result = Clip.read(board,app:"test",name:"test"), result.kind == clip.kind, result.identity == clip.identity else {print("Failed \(clip.kind)");exit(1)}
                print("Round trip OK \(clip.kind)")
            }
        }
    }
}
