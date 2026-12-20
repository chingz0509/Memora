import AppKit
@main struct Test {
    static func checkCapacity() {
        var history = History()
        let mb = 1024 * 1024
        for n in 1...4 {
            history.insert(Clip(kind: .picture, content: "image", image: Data(repeating: UInt8(n), count: 15 * mb),
                                work: true))
        }
        history.insert(.plain("first", from: "Test"))
        history.insert(.plain("second", from: "Test"))
        let ids = history.clips.map(\.id)
        let tooLarge = Clip(kind: .picture, content: "big", image: Data(repeating: 5, count: 6 * mb))
        precondition(!history.insert(tooLarge) && history.clips.map(\.id) == ids)
        history.insert(.plain("first", from: "Test"))
        precondition(history.clips.count == 6 && history.clips.first?.content == "first")
        let remaining = history.budget - history.clips.filter(\.protected).reduce(0) { $0 + $1.size }
        let fits = Clip(kind: .picture, content: "ok", image: Data(repeating: 6, count: remaining - "ok".utf8.count))
        precondition(history.insert(fits) && history.clips.count == 5 && history.clips.first?.id == fits.id)
        history.limit = 3
        history.prune(days: 0)
        precondition(history.clips.count == 4 && !history.insert(.plain("new", from: "Test")))
        let work = history.clips.first(where: { $0.work })!
        precondition(!history.toggleWork(work.id))
        history.limit = 4
        precondition(history.toggle(work.id) && history.toggleWork(work.id))
        precondition(history.clips.first(where: { $0.id == work.id })?.unprotectedAt == nil)
        let now = Date()
        precondition(history.toggle(work.id, now: now))
        precondition(history.clips.first(where: { $0.id == work.id })?.unprotectedAt == now)
        print("Capacity rejection, fitting replacement, lowered limits and dual protection passed")
    }
    static func main() {
        checkCapacity()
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
        precondition(history.clips.count == 101 && history.clips.last!.star)
        precondition(!Clipboard.allowed(types:["org.nspasteboard.ConcealedType"],app:"x"))
        precondition(!Clipboard.allowed(types:["public.plain-text"],app:"com.agilebits.onepassword"))
        precondition(Clipboard.allowed(types:["public.plain-text"],app:"com.apple.Safari"))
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
                guard Clipboard.write(clip, to: board), let result = Clipboard.read(board,app:"test",name:"test"), result.kind == clip.kind, result.identity == clip.identity else {print("Failed \(clip.kind)");exit(1)}
                print("Round trip OK \(clip.kind)")
            }
        }
    }
}
