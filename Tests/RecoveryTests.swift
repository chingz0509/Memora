import AppKit
import CryptoKit

@main struct RecoveryTests {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let key = SymmetricKey(size: .bits256)
        let url = folder.appendingPathComponent("mock.enc")
        var canWrite = true
        let archive = Archive(url: url) { _ in
            guard canWrite else { throw VaultError.unavailable }
            return key
        }
        let model = Controller(archive: archive)
        model.panel = Tray(contentRect: .zero, styleMask: [.nonactivatingPanel,.borderless], backing: .buffered, defer: false)
        model.pasteboard = board
        model.restore(Preferences(started: true))
        var a = Clip.plain("first private item", from: "Example")
        a.time = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        let b = Clip.plain("second private item", from: "Example")
        model.insertClip(a)
        model.insertClip(b)
        model.togglePin(a)
        precondition(model.visible.first?.id == a.id && model.visible.first!.protected)
        precondition(model.saveMemo(a.id, input: "  Private Memo  "))
        precondition(!model.saveMemo(a.id, input: String(repeating: "a", count: 201)))
        model.query = "置顶 memo"
        precondition(model.visible.map(\.id) == [a.id])
        model.query = ""
        model.dateFilter = .yesterday
        precondition(model.visible.map(\.id) == [a.id])
        model.dateFilter = .today
        precondition(model.visible.map(\.id) == [b.id])
        model.dateFilter = .custom(a.time, b.time)
        precondition(model.visible.count == 2)
        model.dateFilter = .all
        let range = DayFilter.week.interval()!
        precondition(range.contains(range.lowerBound) && !range.contains(range.upperBound))
        model.cleanRegular([a.id])
        precondition(model.visible.count == 2)
        model.togglePin(a)
        model.favorite(a)
        model.favorite(b)
        model.tab = .favorites
        model.favoriteSort = .oldest
        precondition(model.visible.first?.id == a.id)
        model.favoriteSort = .added
        precondition(model.visible.first?.id == b.id)
        model.moveFavorite(a, offset: -1)
        precondition(model.favoriteSort == .manual && model.visible.first?.id == a.id)
        model.insertClip(.plain(b.content, from: "updated"))
        precondition(model.visible.first?.id == a.id)
        model.togglePin(a)
        let group = model.createGroup("Travel", members: [a.id])!
        model.setStorage(.all)
        let backup = model.exportSnapshot(onlyStars: false)
        let secret = UUID().uuidString
        let data = try PortableBackup.encode(backup, password: secret)
        let second = try PortableBackup.encode(backup, password: secret)
        precondition(data != second && data.range(of: Data("Private Memo".utf8)) == nil)
        precondition((try? PortableBackup.encode(backup, password: "short")) == nil)
        precondition((try? PortableBackup.decode(data, password: "wrong password")) == nil)
        var damaged = data
        damaged[damaged.count - 1] ^= 1
        precondition((try? PortableBackup.decode(damaged, password: secret)) == nil)
        let file = folder.appendingPathComponent("test.memora")
        try data.write(to: file)
        let recovered = try PortableBackup.read(file, password: secret)
        precondition(recovered.clips.count == 2 && recovered.groups == [group])
        let before = try Data(contentsOf: url)
        canWrite = false
        let third = Clip.plain("third", from: "app")
        let more = LibrarySnapshot(clips:[third], groups:[])
        do { try model.mergeLibrary(more); fatalError("write must fail") } catch RecoveryError.write {}
        canWrite = true
        let after = try Data(contentsOf: url)
        precondition(before == after && model.history.clips.count == 2)
        let tooMany = LibrarySnapshot(clips:(0..<100).map { Clip.plain("text \($0)", from: "app") }, groups:[])
        do { try model.mergeLibrary(tooMany); fatalError("must not evict") } catch RecoveryError.full {}
        precondition(model.history.clips.count == 2)
        model.clearHistory()
        let local = Clip.plain(a.content, from: "local")
        model.insertClip(local)
        let other = model.createGroup("travel")!
        try model.mergeLibrary(recovered)
        try model.mergeLibrary(recovered)
        let saved = try archive.loadLibrary()
        precondition(saved.groups == [other] && saved.clips.count == 2)
        let merged = saved.clips.first { $0.id == local.id }!
        precondition(merged.star && merged.pinnedAt != nil && merged.memo == "Private Memo" && merged.groupIDs == [other.id])
        model.setStorage(.favorites)
        try model.mergeLibrary(more)
        let stored = try archive.load()
        precondition(stored.count == 2 && model.history.clips.count == 3)
        print("Backup password, authenticated bytes, capacity, write failure, duplicate merge, scoped save, pin, memo, dates and sorting passed")

        model.delete(third)
        precondition(model.undoBatch?.clips.count == 1)
        model.undoDeletion()
        precondition(model.history.clips.count == 3 && model.undoBatch == nil)
        model.beginSelection()
        model.markAll()
        model.requestDeletion()
        model.confirmDeletion(model.deletion!)
        precondition(model.history.clips.isEmpty && model.undoBatch?.clips.count == 3)
        model.insertClip(.plain(a.content, from: "fresh"))
        model.undoDeletion()
        precondition(model.history.clips.count == 3 && model.history.clips.first?.memo == "Private Memo")
        let restored = try archive.load()
        precondition(restored.count == 2)
        model.delete(third)
        let batch = model.undoBatch!
        model.undoBatch = UndoBatch(clips: batch.clips, order: batch.order, deadline: .distantPast)
        model.undoDeletion()
        precondition(model.undoBatch == nil && model.history.clips.count == 2)
        model.clearHistory()
        model.undoDeletion()
        precondition(model.history.clips.isEmpty)
        model.setStorage(.session)
        print("Single and batch undo, duplicate recapture, expiry, clear and favorites-only archive passed")

        let missing = folder.appendingPathComponent("absent")
        let link = Clip(kind: .files, content: "absent", files: [missing], star: true)
        model.insertClip(link)
        precondition(model.history.relocate(link.id, index: 0, old: missing, new: file))
        precondition(model.selected?.id == link.id && model.selected?.content == file.lastPathComponent)
        model.insertClip(Clip(kind: .files, content: "test.memora", files: [file]))
        precondition(model.history.clips.count == 1 && model.selected?.star == true)
        model.insertClip(a)
        model.insertClip(b)
        model.beginSelection()
        model.mark(a)
        model.mark(b)
        model.startSequence()
        precondition(board.string(forType: .string) == a.content && model.sequenceIDs == [b.id])
        model.advanceSequence()
        precondition(board.string(forType: .string) == b.content && model.sequenceIDs.isEmpty)
        model.beginSelection()
        model.mark(link)
        model.mark(b)
        try FileManager.default.removeItem(at: file)
        let change = board.changeCount
        model.startSequence()
        precondition(board.changeCount == change && model.sequenceIDs.count == 2)
        model.skipSequence()
        model.clearHistory()
        precondition(model.sequenceIDs.isEmpty)
        model.feedback.hideMessage()
        print("File relocation, identity refresh, sequence order, missing file, skip and stop passed")

        let combo = RecordedKey.make(code: 0, flags: [.command,.control])!
        precondition(RecordedKey.make(code: 0, flags: [.shift]) == nil)
        model.setCombination(combo, preset: nil, forCapture: false)
        model.setCombination(combo, preset: nil, forCapture: true)
        precondition(!model.keyHint.isEmpty && model.prefs.customCaptureKey == nil)
        let prefs = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(model.prefs))
        precondition(prefs.hotkey.0 == "⌃⌘A" && prefs.favoriteSort == FavoriteSort.manual.rawValue)
        model.prefs.panelWidth = 800
        model.prefs.panelHeight = 384
        let screen = NSRect(x: -1500,y: 47,width: 1400,height: 900)
        for position in PanelPosition.allCases {
            model.prefs.panelPosition = position.rawValue
            let frame = Controller.panelFrame(in: screen, under: nil, prefs: model.prefs, pointer: screen.origin)
            precondition(screen.contains(frame) && frame.width == 800 && frame.height == 384)
        }
        print("Custom shortcut guard, preference round trip, screen positions and dimensions passed")
    }
}
