import AppKit
import CryptoKit

@main struct EverydayTests {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let key = SymmetricKey(size: .bits256)
        let archive = Archive(url: folder.appendingPathComponent("test.enc")) { _ in key }
        let model = Controller(archive: archive)
        model.panel = Tray(contentRect: .zero, styleMask: [.nonactivatingPanel,.borderless], backing: .buffered, defer: false)
        model.pasteboard = board
        model.restore(Preferences(started: true))
        let mixed = try formats(board)
        actions(model, mixed, board)
        try storage(model, archive)
        try firstRecording(in: folder, key: key, board: board)
        sequence(model, board: board)
        clipboardItemBoundaries(model, board: board)
        try legacyRichText(in: folder, key: key, board: board)
        cleanupPlans(model)
        capacity()
        model.feedback.hideMessage()
        print("Quick paste, drafting, link metadata, mixed formats, pause, cleanup, drops, storage review and restore totals passed")
    }

    @MainActor static func firstRecording(in folder: URL, key: SymmetricKey, board: NSPasteboard) throws {
        let previous = Clip.plain("already on the clipboard", from: "Test")
        precondition(Clipboard.write(previous, to: board))
        let revision = board.changeCount
        for scope in StorageScope.savedScopes {
            var keyAvailable = false
            let archive = Archive(url: folder.appendingPathComponent(scope.id)) { _ in
                guard keyAvailable else { throw VaultError.unavailable }
                return key
            }
            let fixture = Controller(archive: archive)
            fixture.pasteboard = board
            fixture.record()
            precondition(fixture.firstRecordingPrompt && fixture.demo && !fixture.prefs.started && fixture.timer == nil)
            fixture.firstRecordingPrompt = false
            precondition(fixture.demo && !fixture.recording && board.changeCount == revision)
            fixture.record()
            do {
                try fixture.startFirstRecording(scope)
                preconditionFailure("An unavailable key must leave recording off")
            } catch VaultError.unavailable {}
            precondition(fixture.demo && !fixture.prefs.started && fixture.firstRecordingPrompt && fixture.timer == nil)
            keyAvailable = true
            if scope == .all { try fixture.startFirstRecording() }
            else { try fixture.startFirstRecording(scope) }
            fixture.poll()
            precondition(!fixture.firstRecordingPrompt && !fixture.demo && fixture.prefs.started && fixture.recording &&
                         fixture.prefs.storage == scope && fixture.history.clips.isEmpty && board.changeCount == revision)
            var favorite = Clip.plain("favorite", from: "Test")
            favorite.star = true
            let regular = Clip.plain("regular", from: "Test")
            fixture.insertClip(favorite)
            fixture.insertClip(regular)
            fixture.setRecording(false)
            precondition(fixture.writer.flush())
            let reopened = Controller(archive: archive)
            reopened.restore(fixture.prefs)
            let expected: Set<UUID> = scope == .favorites ? [favorite.id] : [favorite.id, regular.id]
            precondition(!reopened.demo && Set(reopened.history.clips.map(\.id)) == expected)
            reopened.pasteboard = board
            reopened.restoreRecording()
            precondition(reopened.recording && reopened.lastChange == board.changeCount)
            reopened.record()
            precondition(!reopened.recording && reopened.timer == nil)
            let afterPause = Controller(archive: archive)
            afterPause.pasteboard = board
            afterPause.restore(reopened.prefs)
            afterPause.restoreRecording()
            precondition(afterPause.recording && afterPause.timer != nil)
            afterPause.setRecording(false)
        }
        print("First recording consent, key failure, clipboard boundary and both saved scopes passed")
    }

    @MainActor static func sequence(_ model: Controller, board: NSPasteboard) {
        model.setStorage(.session)
        model.clearHistory()
        let a = Clip.plain("Field A", from: "Test")
        let b = Clip.plain("Field B", from: "Test")
        let c = Clip.plain("Field C", from: "Test")
        let d = Clip.plain("Field D", from: "Test")
        for clip in [a, b, c, d] { model.insertClip(clip) }

        let revision = board.changeCount
        let demo = Controller(archive: model.archive)
        demo.pasteboard = board
        demo.openSequence()
        let sample = demo.visible[0]
        demo.toggleSequenceItem(sample)
        precondition(demo.sequenceIDs == [sample.id])
        demo.advanceSequence()
        precondition(demo.sequenceSession == nil && demo.demo && !demo.recording && board.changeCount == revision)

        model.openSequence()
        let session = model.sequenceSession
        precondition(session != nil && model.sequenceIDs.isEmpty)
        model.toggleSequenceItem(a)
        model.toggleSequenceItem(a)
        precondition(model.sequenceIDs.isEmpty && model.sequenceSession == session && board.changeCount == revision)
        model.toggleSequenceItem(a)
        model.beginSelection()
        model.mark(b)
        model.mark(c)
        model.enqueueSelection()
        model.appendToSequence([a.id, d.id, UUID()])
        precondition(model.sequenceSession == session && model.sequenceIDs == [a.id, b.id, c.id, d.id] &&
                     board.changeCount == revision && !model.selecting)
        model.moveSequenceItem(d.id, to: b.id)
        model.moveSequenceItem(a.id, to: d.id)
        precondition(model.sequenceIDs == [d.id, a.id, b.id, c.id] && board.changeCount == revision)
        model.advanceSequence(manual: true)
        precondition(board.string(forType: .string) == d.content && model.sequenceIDs == [a.id, b.id, c.id])
        let afterCopy = board.changeCount
        model.skipSequence()
        precondition(board.changeCount == afterCopy && model.sequenceIDs == [b.id, c.id])
        model.stopSequence()
        model.advanceSequence()
        precondition(model.sequenceSession == nil && model.sequenceIDs.isEmpty && board.changeCount == afterCopy &&
                     model.history.clips.count == 4)
        model.appendToSequence([a.id, b.id, c.id, d.id])
        model.moveSequenceItem(d.id, to: a.id)
        for expected in [d, a, b, c] {
            model.advanceSequence(manual: true)
            let field = NSTextView(frame: .zero)
            precondition(field.readSelection(from: board) && field.string == expected.content)
        }
        precondition(model.sequenceIDs.isEmpty && model.sequenceSession == nil)
        print("Independent queue, append, reorder, four AppKit paste targets, skip and end passed")
    }

    @MainActor static func clipboardItemBoundaries(_ model: Controller, board: NSPasteboard) {
        let first = NSPasteboardItem()
        precondition(first.setString("plain Alpha", forType: .string))
        let second = NSPasteboardItem()
        precondition(second.setString("<b>rich Beta</b>", forType: .html))
        board.clearContents()
        precondition(board.writeObjects([first, second]))
        model.recording = true
        model.poll()
        guard let card = model.history.clips.first else { preconditionFailure("Missing copied text") }
        precondition(card.content == "plain Alpha" && card.html == nil)
        precondition(model.choose(card, copyOnly: true, plainOnly: false))
        precondition(board.string(forType: .string) == card.content && board.data(forType: .html) == nil)
        precondition(model.lastChange == board.changeCount)
        let destination = NSTextView(frame: .zero)
        precondition(destination.readSelection(from: board) && destination.string == card.content)
        print("Clipboard item isolation verified through capture and AppKit paste")
    }

    @MainActor static func legacyRichText(in folder: URL, key: SymmetricKey, board: NSPasteboard) throws {
        let archive = Archive(url: folder.appendingPathComponent("old-clipboard.enc")) { _ in key }
        var legacy = Clip.plain("plain Alpha", from: "Fixture")
        legacy.html = Data("<b>rich Beta</b>".utf8)
        try archive.save([legacy])
        let model = Controller(archive: archive)
        model.pasteboard = board
        model.panel = Tray(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        var prefs = Preferences(started: true)
        prefs.storage = .all
        model.restore(prefs)
        let restored = model.history.clips.first!
        precondition(restored.id == legacy.id && restored.hasFormatting && !restored.canPasteRichText)
        precondition(model.choose(restored, copyOnly: true, plainOnly: false))
        let destination = NSTextView(frame: .zero)
        precondition(board.data(forType: .html) == nil && destination.readSelection(from: board))
        precondition(destination.string == restored.content)
        print("Old mixed clipboard records paste their preview as plain text")
    }

    static func formats(_ board: NSPasteboard) throws -> Clip {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.bitmapData?.initialize(repeating: 255, count: rep.bytesPerRow * 2)
        let png = rep.representation(using: .png, properties: [:])!
        let html = Data("<style>hidden</style><b>A &amp; B</b><br>C".utf8)
        board.clearContents()
        board.setData(html, forType: .html)
        guard var mixed = Clipboard.read(board, app: "", name: "Test") else { fatalError("HTML-only copy") }
        precondition(mixed.content == "A & B\nC" && mixed.html == html)
        let original = mixed
        mixed.companionImage = png
        precondition(mixed.identity != original.identity && mixed.size == original.size + png.count)
        for order: Bool? in [nil, false, true] {
            mixed.imageFirst = order
            precondition(Clipboard.write(mixed, to: board))
            precondition(board.pasteboardItems?.count == (order == nil ? 1 : 2))
            let read = Clipboard.read(board, app: "", name: "Test")
            precondition(read?.identity == mixed.identity && read?.imageFirst == order)
        }
        let backup = try PortableBackup.encode(LibrarySnapshot(clips: [mixed], groups: []), password: "fixture-12345")
        let decoded = try PortableBackup.decode(backup, password: "fixture-12345")
        precondition(decoded.clips.first?.identity == mixed.identity)
        return mixed
    }

    @MainActor static func actions(_ model: Controller, _ mixed: Clip, _ board: NSPasteboard) {
        let first = Clip.plain("first", from: "app")
        model.insertClip(first)
        model.togglePin(first)
        model.insertClip(mixed)
        model.prefs.quickPaste = true
        let revision = board.changeCount
        model.performQuickPaste(.plain, revision: revision, target: nil)
        precondition(board.string(forType: .string) == mixed.content && board.data(forType: .html) == nil && board.data(forType: .png) == nil)
        let changed = board.changeCount
        if !CGPreflightPostEventAccess() {
            model.pasteIfSafe(to: .current, change: changed)
            precondition(model.needsPasteAccess && model.pendingPaste == nil && board.changeCount == changed)
            precondition(model.feedback.message?.contains("⌘V") == true)
            precondition(model.prefs.pasteAccessConfirmationPending == true)
            model.updatePasteAccess(false, systemTrusted: true)
            precondition(model.pasteAccess == .awaitingSystem && !model.hasPasteAccess)
            precondition(model.prefs.pasteAccessConfirmationPending == true)
            model.needsPasteAccess = false
            model.updatePasteAccess(true)
            precondition(model.hasPasteAccess && model.prefs.pasteAccessConfirmationPending == nil)
            precondition(model.feedback.message == "可以直接粘贴了")
            model.feedback.hideMessage()
            model.updatePasteAccess(true)
            precondition(model.feedback.message == nil && board.changeCount == changed)
        }
        model.performQuickPaste(.previous, revision: revision, target: nil)
        precondition(board.changeCount == changed)
        precondition(Clipboard.write(mixed, to: board))
        model.performQuickPaste(.previous, revision: board.changeCount, target: nil)
        precondition(board.string(forType: .string) == first.content)
        model.newDraft()
        model.draft = "new card"
        model.cancelDraft()
        precondition(model.discardPrompt && model.draft == "new card")
        model.discardPrompt = false
        model.commitDraft(copy: true)
        precondition(model.draft == nil && board.string(forType: .string) == "new card")
        let new = model.history.clips.first!
        let recent = model.recentRegular(minutes: 5)
        precondition(Set(recent.map(\.id)) == [mixed.id, new.id])
        let cleanup = model.planCleanup(recent)
        model.placeCard(mixed.id, at: .favorite)
        model.applyCleanup(cleanup)
        precondition(model.history.clips.map(\.id) == [mixed.id, first.id])
        model.placeCard(mixed.id, at: .group)
        precondition(model.saveMemo(mixed.id, input: "memo"))
        let date = Date().addingTimeInterval(5000)
        model.setExpiry(mixed, date: date)
        model.startEditing(model.history.clips.first!)
        model.draft = "in-place"
        model.commitDraft(replacing: true)
        let updated = model.history.clips.first!
        precondition(updated.id == mixed.id && updated.star && updated.work && updated.expiresAt == date)
        precondition(updated.memo == "memo" && !updated.hasFormatting && updated.content == "in-place")
        var expired = mixed
        expired.expiresAt = .distantPast
        model.beginDraft("merged", sources: [first, expired])
        model.commitDraft(copy: true)
        precondition(model.draft == nil && board.string(forType: .string) == "new card")
        var link = Clip.plain("https://example.org/entry", from: "Browser")
        link.title = "Browser title"
        precondition(Clipboard.write(link, to: board))
        precondition(Clipboard.read(board, app: "", name: "")?.title == link.title)
        model.insertClip(link)
        model.applyLinkMetadata(link, title: "Test title", icon: mixed.companionImage)
        precondition(model.history.search("Test title", tab: .history).first?.siteIcon == mixed.companionImage)
        model.recording = true
        model.pauseForMinutes(1441)
        precondition(model.recording)
        model.pauseForMinutes(17)
        precondition(!model.recording && abs(model.prefs.pauseUntil!.timeIntervalSinceNow - 1020) < 3)
        model.cancelResume()
        model.clearHistory()
    }

    @MainActor static func cleanupPlans(_ model: Controller) {
        model.clearHistory()
        model.prefs.promoteUsed = true
        let clips = (0..<51).map { Clip.plain("cleanup \($0)", from: "Test") }
        for clip in clips { precondition(model.insertClip(clip)) }
        let limits = HistoryLimits(count: 50, capacityMiB: 32, days: 7)
        let original = model.planLimits(limits)!
        precondition(original.records.map(\.id) == [clips[0].id])

        model.recordUse(clips[0].id)
        model.applyCleanup(original)
        precondition(model.history.clips.count == 51 && model.prefs.limit == 100)
        precondition(model.capacityWarning.contains("请重新选择"))

        let revised = model.planLimits(limits)!
        precondition(revised.records.map(\.id) == [clips[1].id])
        model.applyCleanup(revised)
        precondition(model.history.clips.map(\.id) == clips.reversed().filter { $0.id != clips[1].id }.map(\.id))
        precondition(model.prefs.limit == 50 && model.history.limit == 50 && model.capacityWarning.isEmpty)
        print("Stale capacity confirmation cancels; renewed confirmation applies exactly its planned removals")
    }

    @MainActor static func storage(_ model: Controller, _ archive: Archive) throws {
        var old = Clip.plain("old", from: "App")
        old.time = Date().addingTimeInterval(-100 * 86400)
        model.insertClip(old)
        let stale = model.reviewLibrary()
        model.prepareClear()
        let b = Clip.plain("new", from: "test")
        model.insertClip(b)
        model.confirmClearHistory()
        model.setStorage(.all, reviewed: stale)
        precondition(model.history.clips.count == 2 && model.prefs.storage == .session)
        model.setStorage(.all, reviewed: model.reviewLibrary())
        let saved = try archive.load()
        precondition(saved.count == 2 && saved.last?.unprotectedAt != nil && saved.last?.time == old.time)
        let temporary = model.planStorageChange(to: .session)!
        precondition(temporary.destructive && temporary.review.records.count == 2)
        model.setStorage(temporary.target, reviewed: temporary.review)
        let remainingArchive = try archive.load()
        precondition(remainingArchive.isEmpty && model.history.clips.count == 2)
        let c = Clip.plain("third", from: "App")
        model.insertClip(c)
        for clip in [old,b,c] { model.placeCard(clip.id, at: .favorite) }
        model.tab = .favorites
        model.placeCard(c.id, at: .favoritePosition(old.id))
        precondition(model.visible.map(\.id) == [b.id,old.id,c.id])
        let group = model.createGroup("Test group")!
        model.placeCard(c.id, at: .group)
        precondition(model.groupDrop?.id == c.id)
        model.groupDrop = nil
        var expired = Clip.plain("expired", from: "")
        expired.expiresAt = .distantPast
        let extra = Clip.plain("other", from: "app")
        try model.mergeLibrary(LibrarySnapshot(clips: [extra, expired, c], groups: [group]))
        precondition(model.recoverySummary.contains("新增 1 条，合并 1 条，跳过已到期 1 条"))
        precondition(model.recoverySummary.contains("仅本次可用 2 条"))
        model.prepareClear()
        model.confirmClearHistory()
        precondition(model.history.clips.isEmpty && model.groups.isEmpty)
    }

    static func capacity() {
        var history = History(limit: 1, budget: 32)
        let favorite = Clip.plain("saved", from: "test")
        let regular = Clip.plain("regular", from: "test")
        history.insert(favorite)
        precondition(history.toggle(favorite.id))
        history.insert(regular)
        precondition(!history.toggle(favorite.id) && history.clips.count == 2)
        precondition(history.used == regular.size && history.favoriteBytes == favorite.size)
        var full = (0..<History.favoriteLimit).map { Clip(kind: .text, content: "item\($0)", star: true) }
        full.append(regular)
        precondition(history.replaceExactly(full))
        precondition(!history.toggle(regular.id) && !history.clips.last!.star)
        precondition(history.insert(.plain("replacement", from: "")) && history.clips.count == History.favoriteLimit + 1)
    }
}
