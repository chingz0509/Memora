import AppKit
import CryptoKit

@main struct LibraryTest {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        let url = folder.appendingPathComponent("test.enc")
        let archive = Archive(url: url) { _ in key }
        let model = Controller(archive: archive)
        model.pasteboard = board
        model.panel = Tray(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        let before = board.changeCount
        model.mergeCopy()
        precondition(board.changeCount == before && model.createGroup("demo") == nil)

        let old = Data(#"{"started":true,"persist":true,"days":7,"limit":100,"resume":false,"paste":false,"shortcut":0,"excluded":{}}"#.utf8)
        let legacy = try JSONDecoder().decode(Preferences.self, from: old)
        let a = Clip(kind: .text, content: "alpha", star: true)
        let b = Clip(kind: .text, content: "beta", work: true)
        let c = Clip.plain("gamma", from: "private")
        try archive.save([a,b,c])
        model.restore(legacy)
        precondition(model.prefs.storage == .all && model.history.budget == 64 * 1024 * 1024)
        precondition(model.visible.map(\.id) == [a.id,b.id,c.id] && !model.locked)
        let group = model.createGroup("  Project  ", members: [a.id,c.id])!
        let other = model.createGroup("Other", members: [a.id])!
        for invalid in ["  ", "历史", "工作", "收藏", "proJECT", "a\nb", String(repeating:"a", count:31)] {
            precondition(model.createGroup(invalid) == nil)
        }
        model.renameGroup(group.id, to: "Renamed")
        model.moveGroup(other.id, by: -1)
        precondition(model.groups.map(\.name) == ["Other","Renamed"])
        model.tab = .group(group.id)
        model.query = "gam"
        model.kind = .text
        precondition(model.visible.map(\.id) == [c.id])
        let copy = Clip.plain("gamma", from: "second copy")
        model.insertClip(copy)
        precondition(model.visible.map(\.id) == [c.id] && model.selected!.protected)
        precondition(model.selected?.source == "second copy")
        model.query = ""
        model.kind = nil
        precondition(model.writer.flush())
        let restored = Controller(archive: archive)
        restored.restore(model.prefs)
        precondition(restored.groups == model.groups && restored.history.clips.count == 3)
        let bytes = try Data(contentsOf: url)
        precondition(bytes.range(of: Data("Renamed".utf8)) == nil)
        let failure = Controller(archive: Archive(url: url) { _ in throw VaultError.unavailable })
        failure.restore(legacy)
        failure.setStorage(.favorites)
        let unchanged = try Data(contentsOf: url)
        precondition(failure.locked && unchanged == bytes && failure.prefs.storage == .all)
        print("0.5.3 migration, locked storage, encrypted groups, ordering, name validation and deduplication passed")

        model.setStorage(.favorites)
        precondition(model.prefs.storage == .favorites && model.history.clips.count == 3)
        let onlyStars = try archive.loadLibrary()
        precondition(onlyStars.clips.map(\.id) == [a.id] && onlyStars.groups == model.groups)
        let saved = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(model.prefs))
        let next = Controller(archive: archive)
        next.restore(saved)
        precondition(next.history.clips.map(\.id) == [a.id] && next.groups == model.groups)
        precondition(next.history.clips[0].groupIDs == [group.id, other.id])
        model.favorite(a)
        precondition(model.deletion?.action == .unstarSingle)
        model.deletion = nil
        precondition(model.writer.flush())
        let retained = try archive.load()
        precondition(retained.map(\.id) == [a.id])
        model.favorite(a)
        model.confirmDeletion(model.deletion!)
        precondition(model.writer.flush())
        let none = try archive.load()
        precondition(none.isEmpty && model.history.clips.count == 3)
        model.favorite(a)
        model.removeGroup(group.id)
        precondition(model.tab == .history && model.history.clips.count == 3)
        precondition(model.history.clips.first!.unprotectedAt != nil)
        model.setStorage(.all)
        model.applyCleanup(model.planCleanup(model.history.clips))
        precondition(model.writer.flush())
        let kept = try archive.load()
        precondition(kept.map(\.id) == [a.id,b.id])
        model.setStorage(.session)
        precondition(!FileManager.default.fileExists(atPath: url.path) && model.groups.count == 1)
        model.clearHistory()
        precondition(model.groups.isEmpty)
        print("Favorites-only archive excludes Work and group-only clips, unstar, scope changes and regular cleanup passed")

        let style = NSAttributedString(string: "Style", attributes: [.font: NSFont.boldSystemFont(ofSize: 16)])
        let rtf = style.rtf(from: NSRange(location: 0, length: style.length), documentAttributes: [:])!
        let html = Data("<strong>Style</strong>".utf8)
        var rich = Clip.plain("Style", from: "test")
        rich.rtf = rtf
        rich.html = html
        rich.pasteFormatsCapturedTogether = true
        precondition(Clipboard.write(rich, to: board))
        let captured = Clipboard.read(board, app: "test", name: "Example")!
        precondition(captured.rtf == rtf && captured.html == html && captured.content == "Style")
        precondition(captured.size == rtf.count + html.count + 5)
        precondition(captured.identity != Clip.plain("Style", from: "test").identity)
        model.insertClip(captured)
        model.setStorage(.all)
        let recovered = try archive.load().first!
        precondition(recovered.rtf == rtf && recovered.html == html)
        model.prefs.plainByDefault = true
        model.choose(recovered)
        precondition(board.string(forType: .string) == "Style" && board.data(forType: .rtf) == nil && board.data(forType: .html) == nil)
        model.choose(recovered, plainOnly: false)
        precondition(board.data(forType: .rtf) == rtf && board.data(forType: .html) == html)
        board.clearContents()
        precondition(board.setData(rtf, forType: .rtf))
        precondition(Clipboard.read(board, app: "test", name: "test")?.content == "Style")
        var large = Clip.plain("fallback", from: "test")
        large.html = Data(repeating: 0, count: 2 * 1024 * 1024 + 1)
        large.pasteFormatsCapturedTogether = true
        precondition(Clipboard.write(large, to: board))
        let fallback = Clipboard.read(board, app: "test", name: "test")!
        precondition(!fallback.hasFormatting && fallback.content == "fallback")
        model.clearHistory()
        model.setStorage(.session)
        print("RTF, HTML, RTF-only text, format limits, plain override and rich archive round trip passed")

        let path = Clip(kind: .files, content: "file", files: [URL(fileURLWithPath: "/mock.txt")])
        let image = Clip(kind: .picture, content: "picture", recognition: .finished("OCR"))
        for clip in [path,image,a] { model.insertClip(clip) }
        model.beginSelection()
        model.mark(image)
        model.mark(a)
        model.mark(path)
        precondition(model.mergedText() == "OCR\nalpha\n/mock.txt")
        model.mergeOrder = .display
        model.mergeSeparator = .space
        precondition(model.mergedText() == "alpha OCR /mock.txt")
        model.mergeOrder = .reverse
        model.mergeSeparator = .paragraph
        model.mergeCopy(edit: true)
        precondition(model.draft == "/mock.txt\n\nOCR\n\nalpha")
        model.draft = nil
        model.mergeOrder = .selection
        model.mergeSeparator = .comma
        model.mergeCopy()
        precondition(board.string(forType: .string) == "OCR, alpha, /mock.txt" && !model.selecting)
        let missing = Clip(kind: .picture, content: "missing", recognition: .failed)
        model.insertClip(missing)
        model.beginSelection()
        model.markAll()
        let unchangedCount = board.changeCount
        model.mergeCopy()
        precondition(model.mergedText() == nil && board.changeCount == unchangedCount)
        model.feedback.hideMessage()
        model.clearHistory()
        for i in 0..<60 { model.insertClip(.plain("test \(i)", from: "test")) }
        model.applyCleanup(model.planLimits(HistoryLimits(count: 50, capacityMiB: 32, days: 7))!)
        precondition(model.history.clips.count == 50 && model.history.budget == 32 * 1024 * 1024)
        model.applyCleanup(model.planLimits(HistoryLimits(count: 100, capacityMiB: 64, days: 7))!)
        model.clearHistory()
        for n in 1...3 {
            model.insertClip(Clip(kind: .picture, content: "image", image: Data(repeating: UInt8(n), count: 12 * 1024 * 1024),
                                  star: true, recognition: .finished("")))
        }
        model.applyCleanup(model.planLimits(HistoryLimits(count: 100, capacityMiB: 32, days: 7))!)
        precondition(model.history.budget == 32 * 1024 * 1024 && model.capacityWarning.isEmpty && model.history.used == 0 && model.history.favoriteBytes >= 36 * 1024 * 1024)
        print("Merge order, separators, no silent omissions, count/byte limits and protected capacity passed")
        try testEverydayActions(model, archive: archive)
    }

    @MainActor static func testEverydayActions(_ model: Controller, archive: Archive) throws {
        model.clearHistory()
        let old = Preferences()
        let restored = Controller(archive: archive)
        restored.restore(old)
        precondition(restored.mergeOrder == .selection && restored.mergeSeparator == .line)
        model.mergeOrder = .reverse
        model.mergeSeparator = .none
        var saved = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(model.prefs))
        restored.restore(saved)
        precondition(restored.mergeOrder == .reverse && restored.mergeSeparator == .none)
        saved.mergeOrder = "future"
        restored.restore(saved)
        precondition(restored.mergeOrder == .selection && restored.mergeSeparator == .none)
        model.mergeOrder = .selection
        model.mergeSeparator = .line
        let file = Clip(kind: .files, content: "demo.txt", files: [URL(fileURLWithPath: "/Mock/项目资料/demo.txt")])
        let first = Clip(kind: .text, content: "one", star: true)
        var rich = Clip.plain("two", from: "Pages")
        rich.html = Data("<b>two</b>".utf8)
        rich.pasteFormatsCapturedTogether = true
        for clip in [file,first,rich] { model.insertClip(clip) }
        let group = model.createGroup("旅行计划", members: [rich.id, file.id])!
        model.query = "计划 项目资料 文件"
        precondition(model.visible.map(\.id) == [file.id])
        model.query = "旅行 富文本 pages"
        precondition(model.visible.map(\.id) == [rich.id])
        model.renameGroup(group.id, to: "周报")
        precondition(model.visible.isEmpty)
        model.query = "周报"
        model.setMembers([rich.id], group: group.id, included: false)
        precondition(model.selected?.id == file.id)
        model.clearQuery()
        model.beginSelection()
        model.mark(first)
        model.mark(rich)
        model.insertClip(.plain("one", from: "new source"))
        precondition(model.markedIDs == [first.id, rich.id] && model.mergedText() == "one\ntwo")
        model.setStorage(.favorites)
        model.toggleSelectedFavorites()
        precondition(model.allSelectedStarred && model.writer.flush())
        let stars = try archive.load()
        precondition(stars.map(\.id) == [first.id, rich.id])
        model.toggleSelectedFavorites()
        precondition(model.deletion?.action == .unstar && model.allSelectedStarred)
        model.deletion = nil
        model.tab = .favorites
        model.beginSelection()
        model.markAll()
        model.toggleSelectedFavorites()
        let request = model.deletion!
        model.insertClip(Clip(kind: .text, content: "three", star: true))
        model.confirmDeletion(request)
        precondition(!model.selecting && model.visible.map(\.content) == ["three"] && model.writer.flush())
        let savedStars = try archive.load()
        precondition(savedStars.map(\.content) == ["three"] && model.history.clips.count == 4)
        model.tab = .history
        model.query = "收藏"
        precondition(model.visible.map(\.content) == ["three"])
        model.clearQuery()
        model.select(1)
        let target = model.selected!.id
        model.delete(file)
        precondition(model.deletion?.action == .single && model.history.clips.count == 4)
        model.deletion = nil
        model.delete(file)
        let confirmed = model.deletion!
        model.insertClip(.plain("new", from: "sample"))
        model.confirmDeletion(confirmed)
        precondition(!model.history.clips.contains { $0.id == file.id } && model.history.clips.count == 4)
        model.select(2)
        precondition(model.selected?.id == target)
        model.delete(model.visible[0])
        precondition(model.selected?.id == target && model.deletion == nil && model.history.clips.count == 3)
        model.clearHistory()
        model.setStorage(.session)
        print("Search fields, duplicate selection, merge preferences, batch stars, scoped unstar and protected deletion passed")
    }
}
