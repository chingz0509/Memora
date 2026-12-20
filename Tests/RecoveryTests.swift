import AppKit
import SwiftUI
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
        precondition(model.visible.first?.id == b.id && model.selected?.id == a.id)
        model.tab = .pinned
        precondition(model.visible.map(\.id) == [a.id] && model.visible.first!.protected)
        model.tab = .history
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
        model.applyCleanup(model.planCleanup(model.history.clips.filter { $0.id == a.id }))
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
        let tooMany = LibrarySnapshot(clips:(0..<101).map { Clip.plain("text \($0)", from: "app") }, groups:[])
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
        precondition(ClipDetails.fileInfo(missing) == "文件不存在或无法访问")
        precondition(ClipDetails.fileInfo(folder) == "文件夹")
        precondition(ClipDetails.fileInfo(file) == ClipDetails.bytes(data.count))
        let sample = try Data(contentsOf: URL(fileURLWithPath: "Resources/Fuji.png"))
        precondition(ClipDetails.dimensions(sample)?.contains("像素") == true)
        let link = Clip(kind: .files, content: "absent", files: [missing], star: true)
        model.insertClip(link)
        precondition(model.history.relocate(link.id, index: 0, old: missing, new: file))
        precondition(model.selected?.id == link.id && model.selected?.content == file.lastPathComponent)
        try model.mergeLibrary(LibrarySnapshot(clips: [link, third], groups: []))
        try model.mergeLibrary(LibrarySnapshot(clips: [link, third], groups: []))
        precondition(model.history.clips.count == 2 && model.history.clips.first { $0.id == link.id }?.files == [file])
        model.delete(third)
        model.insertClip(Clip(kind: .files, content: "test.memora", files: [file]))
        precondition(model.history.clips.count == 1 && model.selected?.star == true)
        model.insertClip(a)
        model.insertClip(b)
        model.beginSelection()
        model.mark(a)
        model.mark(b)
        let beforeQueue = board.changeCount
        model.enqueueSelection()
        precondition(board.changeCount == beforeQueue && model.sequenceIDs == [a.id, b.id] && !model.selecting)
        model.advanceSequence()
        precondition(board.string(forType: .string) == a.content && model.sequenceIDs == [b.id])
        model.startEditing(a)
        model.dismiss()
        let revision = board.changeCount
        model.advanceSequence()
        precondition(board.changeCount == revision && model.sequenceIDs == [b.id] && model.draft == a.content)
        precondition(model.feedback.message?.contains("编辑") == true)
        model.draft = nil
        model.advanceSequence()
        precondition(board.string(forType: .string) == b.content && model.sequenceIDs.isEmpty)
        model.beginSelection()
        model.mark(link)
        model.mark(b)
        try FileManager.default.removeItem(at: file)
        let change = board.changeCount
        model.enqueueSelection()
        model.advanceSequence()
        precondition(board.changeCount == change && model.sequenceIDs.count == 2)
        model.skipSequence()
        model.clearHistory()
        precondition(model.sequenceIDs.isEmpty)
        model.feedback.hideMessage()
        print("File relocation, identity refresh, sequence order, missing file, skip and stop passed")

        model.prefs.limit = 50
        model.history = model.prefs.emptyHistory
        let rows = (0..<50).map { Clip.plain("Row \($0)", from: "Editor") }
        for row in rows { model.insertClip(row) }
        model.togglePin(rows[1])
        model.delete(rows[0])
        model.insertClip(.plain("Row 2", from: "Fresh"))
        let newest = Clip.plain("New copy", from: "Fresh")
        model.insertClip(newest)
        model.undoDeletion()
        let proposal = model.undoProposal!
        precondition(proposal.removals == [rows[3].id] && model.history.clips.count == 50)
        model.togglePin(rows[3])
        model.confirmUndo(proposal)
        precondition(model.undoProposal?.removals == [rows[4].id])
        model.confirmUndo(model.undoProposal!)
        precondition(model.history.clips.count == 50 && model.undoBatch == nil)
        precondition(model.history.clips.prefix(2).map(\.id) == [newest.id, rows[2].id])
        precondition(model.history.clips.last?.id == rows[0].id && model.history.clips.last?.unprotectedAt == nil)
        model.clearHistory()
        model.prefs.capacityMiB = 32
        model.history = model.prefs.emptyHistory
        let payload = Data(repeating: 65, count: 2 * 1_048_576 - 100)
        let bulky = (0...16).map { Clip(kind: .text, content: "large \($0)", html: payload) }
        for row in bulky.prefix(16) { model.insertClip(row) }
        model.delete(bulky[0])
        model.insertClip(bulky[16])
        model.undoDeletion()
        precondition(model.undoProposal?.removals == [bulky[1].id])
        let pending = model.undoProposal!
        model.clearHistory()
        model.confirmUndo(pending)
        precondition(model.history.clips.isEmpty && model.undoProposal == nil)
        print("Byte budget and cancellation of a stale undo prompt passed")

        var oldest = a
        oldest.unprotectedAt = a.time
        model.insertClip(oldest)
        model.insertClip(b)
        model.insertClip(third)
        model.delete(oldest)
        model.insertClip(.plain(b.content, from: "Fresh"))
        model.undoDeletion()
        precondition(model.history.clips.map(\.id) == [b.id, third.id, oldest.id])
        precondition(model.history.clips.last?.unprotectedAt == a.time)
        print("Relocated backup, confirmed capacity recovery, recopy order and retention passed")

        model.sourceFilter = "Fresh"
        model.kind = .text
        model.dateFilter = .today
        model.query = "PRIVATE"
        precondition(model.visible.map(\.id) == [b.id])
        model.beginSelection()
        model.markAll()
        model.sourceFilter = "Example"
        precondition(!model.selecting && model.visible.isEmpty)
        model.resetFilters()
        precondition(model.visible.count == 2)
        model.query = ""
        let long = String(repeating: "中文🙂", count: 800) + "Café 目标"
        model.insertClip(Clip(kind: .text, content: long, source: "Fresh"))
        model.query = "CAFÉ 目标"
        precondition(model.visible.count == 1 && model.selected?.content == long)
        let snippet = SearchText.snippet(long, query: model.query)
        precondition(snippet.contains("Café 目标") && snippet.count < 410)
        let highlighted = SearchText.highlight(snippet, query: model.query)
        precondition(String(highlighted.characters) == snippet && highlighted.runs.filter { $0.backgroundColor != nil }.count == 2)
        model.query = ""
        let prior = model.history.clips.map(\.id)
        _ = Clipboard.write(a, to: board)
        let stale = board.changeCount
        _ = Clipboard.write(b, to: board)
        model.clearClipboard(ifUnchanged: stale)
        precondition(board.string(forType: .string) == b.content)
        model.sequenceIDs = [a.id]
        model.pendingPaste = board.changeCount
        model.clearClipboard(ifUnchanged: board.changeCount)
        precondition(board.string(forType: .string) == nil && model.lastChange == board.changeCount)
        precondition(model.sequenceIDs.isEmpty && model.pendingPaste == nil && model.history.clips.map(\.id) == prior)
        _ = Clipboard.write(a, to: board)
        model.clearHistory()
        precondition(board.string(forType: .string) == a.content)
        model.demo = true
        model.clearClipboard(ifUnchanged: board.changeCount)
        precondition(board.string(forType: .string) == a.content)
        model.demo = false
        print("Source filters, snippet highlights, changed clipboard, independent clearing and demo protection passed")

        let older = Clip.plain("repeat", from: "Test")
        model.insertClip(older)
        let captured = model.planCleanup([older])
        model.insertClip(.plain("repeat", from: "New"))
        model.applyCleanup(captured)
        precondition(model.selected?.source == "New")
        model.startEditing(model.selected!)
        model.draft = "fresh"
        model.dismiss()
        precondition(model.draft == "fresh")
        model.saveDraft()
        precondition(model.visible.count == 2 && model.draft == nil && model.selected?.content == "fresh")
        precondition(model.note.contains("包括收藏"))
        model.prefs.promoteUsed = true
        let copied = model.visible.last!
        model.choose(copied, copyOnly: true)
        precondition(model.visible.first?.id == copied.id && model.visible.first?.time == copied.time)
        model.beginSelection()
        model.markAll()
        model.pinSelection()
        precondition(model.allSelectedPinned && model.visible.allSatisfy(\.protected))
        model.pinSelection()
        precondition(!model.allSelectedPinned && !model.visible.contains(where: \.protected))
        model.endSelection()
        precondition(Clip.plain("https://example.org/test", from: "").webURL?.host == "example.org")
        precondition(Clip(kind: .link, content: "file:///tmp/x").webURL == nil)
        precondition(MatchNavigator.ranges("🌈 GO 去 go", "go 去").map(\.location) == [3,6,8])
        let available = folder.appendingPathComponent("available")
        try Data("ok".utf8).write(to: available)
        let pair = Clip(kind: .files, content: "available\nmissing", files: [available, missing])
        model.insertClip(pair)
        let rev = board.changeCount
        precondition(!model.choose(pair) && board.changeCount == rev)
        let partial = model.partialFiles!
        precondition(partial.available == [available])
        model.partialFiles = nil
        model.confirmPartial(partial)
        precondition(Clipboard.read(board, app: "", name: "")?.files == [available])
        precondition(model.history.clips.first?.files.count == 2)
        board.clearContents()
        board.setString(String(repeating:"x", count:524289), forType:.string)
        var reason = ""
        precondition(Clipboard.read(board, app:"", name:"", rejected: { reason = $0 }) == nil && reason.contains("512"))
        model.clearHistory()
        model.feedback.hideMessage()
        print("Recopy-safe cleanup, draft persistence, use ordering, batch pin, URL validation, jump, partial files and size warning passed")

        checkDeletionAndRetention(model, board: board)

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
            let frame = Controller.panelFrame(in: screen, prefs: model.prefs, pointer: screen.origin)
            precondition(screen.contains(frame) && frame.width == 800 && frame.height == 384)
        }
        print("Custom shortcut guard, preference round trip, screen positions and dimensions passed")
    }

    @MainActor static func checkDeletionAndRetention(_ model: Controller, board: NSPasteboard) {
        model.clearHistory()
        let a = Clip.plain("repeated", from: "Notes")
        let b = Clip.plain("other", from: "Notes")
        model.insertClip(a)
        model.insertClip(b)
        model.setRecording(true)
        model.beginSelection()
        model.markAll()
        model.requestDeletion()
        let request = model.deletion!
        precondition(Clipboard.write(Clip.plain(a.content, from: "Mail"), to: board))
        model.confirmDeletion(request)
        precondition(model.history.clips.map(\.id) == [a.id] && model.note.contains("跳过 1 条"))
        precondition(model.undoBatch?.clips.map(\.id) == [b.id])
        model.undoDeletion()
        precondition(model.history.clips.count == 2)
        model.setRecording(false)
        model.favorite(a)
        model.delete(a)
        let single = model.deletion!
        model.insertClip(.plain(a.content, from: "New"))
        model.confirmDeletion(single)
        precondition(model.selected?.star == true && model.undoBatch == nil && model.note.contains("跳过全部"))
        model.clearHistory()

        var due = a
        due.expiresAt = .distantPast
        model.undoBatch = UndoBatch(clips: [due], order: [a.id], deadline: .distantFuture)
        model.undoDeletion()
        precondition(model.history.clips.isEmpty && model.undoBatch == nil && model.note.contains("无法恢复"))
        model.undoBatch = UndoBatch(clips: [due, b], order: [a.id,b.id], deadline: .distantFuture)
        model.undoDeletion()
        precondition(model.history.clips.map(\.id) == [b.id])
        precondition(model.note.contains("恢复 1 条") && model.note.contains("1 条已到期"))

        let expiry = Date().addingTimeInterval(120)
        model.insertClip(a)
        model.setExpiry(a, date: expiry)
        model.delete(a)
        model.insertClip(.plain(a.content, from: "Another app"))
        model.undoDeletion()
        precondition(model.selected?.expiresAt == expiry && model.note.contains("合并 1 条"))
        model.clearHistory()

        model.setStorage(.favorites)
        model.draft = "favorite draft"
        model.saveDraft()
        precondition(model.note.contains("加星后"))
        model.favorite(model.selected!)
        precondition(model.note == "已收藏 · 下次打开仍可用")
        model.favorite(model.selected!)
        let unstar = model.deletion!
        model.insertClip(.plain("favorite draft", from: "new"))
        model.confirmDeletion(unstar)
        precondition(model.selected?.star == true)
        model.setStorage(.all)
        model.draft = "persisted draft"
        model.saveDraft()
        precondition(model.note == "已另存为新记录")
        model.clearHistory()
        model.setStorage(.session)

        model.history.limit = 2
        model.insertClip(a)
        model.insertClip(b)
        model.prefs.promoteUsed = true
        model.choose(a, copyOnly: true)
        var bySize = model.history
        bySize.budget = a.size
        bySize.prune(days: 0, promoteUsed: true)
        precondition(bySize.clips.map(\.id) == [a.id])
        let c = Clip.plain("latest", from: "Notes")
        model.insertClip(c)
        precondition(model.history.clips.map(\.id) == [c.id, a.id])
        precondition(model.history.clips.last?.time == a.time)
        model.prefs.promoteUsed = false
        model.insertClip(b)
        precondition(model.history.clips.map(\.id) == [b.id, c.id])
        model.clearHistory()
        print("Recopy during confirmation, partial and expired undo, expiry merge, storage hints and capacity passed")
    }
}
