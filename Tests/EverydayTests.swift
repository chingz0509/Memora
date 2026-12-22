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
        searchExcerpts()
        mixedSearchAndOCR(board, archive)
        smartContent(board, archive)
        pasteHandoff()
        permissionFallback(board, archive)
        try collectionAndQueueRegressions(board, archive, folder)
        try migration(board, folder, key)
        try basics(board, archive)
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
        print("Drafting, link metadata, mixed formats, pause, cleanup, drops, storage review and restore totals passed")
    }

    @MainActor static func migration(_ board: NSPasteboard, _ folder: URL, _ key: SymmetricKey) throws {
        let raw = Data(#"{"started":true,"days":7,"limit":100,"excluded":{},"persist":false,"resume":false,"manuallyPaused":true,"paste":false,"appLock":true,"filterSensitive":true,"shortcut":1,"captureShortcut":3,"autoClearSeconds":30}"#.utf8)
        let prefs = try JSONDecoder().decode(Preferences.self, from: raw)
        let domain = "local.memora.preferences." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        struct Legacy: Decodable {
            let persist, resume, paste: Bool
            let shortcut: Int
        }
        let missing = Data(#"{"started":true,"days":7,"limit":100,"excluded":{}}"#.utf8)
        let intermediate = try JSONDecoder().decode(Preferences.self, from: missing)
        precondition(intermediate.shouldResume && intermediate.directPaste && intermediate.storage == .all)
        intermediate.save(to: defaults)
        let saved = try JSONDecoder().decode(Legacy.self, from: defaults.data(forKey: Preferences.name)!)
        precondition(saved.persist && saved.resume && saved.paste && saved.shortcut == 0)
        prefs.save(to: defaults)
        let legacy = try JSONDecoder().decode(Legacy.self, from: defaults.data(forKey: Preferences.name)!)
        precondition(!legacy.persist && !legacy.resume && !legacy.paste && legacy.shortcut == 1)
        let url = folder.appendingPathComponent("upgrade.enc")
        var available = false
        let archive = Archive.usingSessionKey(at: url) { _ in
            guard available else { throw VaultError.unavailable }
            return key
        }
        let model = Controller(archive: archive)
        model.pasteboard = board
        model.restore(prefs)
        model.restoreRecording()
        precondition(model.interfaceLocked && !model.locked && !model.recording && prefs.storage == .session)
        precondition(!prefs.directPaste && prefs.hotkey.0 == "⌥⌘V" && prefs.captureKey.2 == 0)
        model.record()
        precondition(!model.recording)
        model.simulatedAuthentication = true
        model.record()
        precondition(model.recording && model.interfaceLocked)
        precondition(Clipboard.write(.plain("123456", from: "fixture"), to: board))
        model.poll()
        precondition(model.history.clips.isEmpty && model.clearRevision == board.changeCount)
        precondition(Clipboard.write(.plain("local sample", from: "fixture"), to: board))
        model.runAutoClear()
        model.poll()
        precondition(model.history.clips.count == 1 && model.writer.flush() && !FileManager.default.fileExists(atPath: url.path))
        model.cancelAutoClear()
        model.setRecording(false)
        model.feedback.hideMessage()
        let seed = Archive(url: url) { _ in key }
        try seed.save([.plain("before clear", from: "fixture")])
        let locked = Controller(archive: archive)
        locked.pasteboard = board
        locked.restore(Preferences(started: true))
        precondition(locked.locked)
        locked.prepareClear()
        locked.confirmClearHistory()
        precondition(locked.locked && !locked.recording && !FileManager.default.fileExists(atPath: url.path))
        available = true
        locked.retryArchiveAccess()
        precondition(!locked.locked && locked.recording)
        locked.insertClip(.plain("after clear", from: "fixture"))
        precondition(locked.writer.flush())
        let restored = try archive.load()
        precondition(restored.map(\.content) == ["after clear"])
        locked.setRecording(false)
        print("Legacy opt-outs, private session, authentication, filtering and key recovery after clear passed")
    }

    @MainActor static func firstRecording(in folder: URL, key: SymmetricKey, board: NSPasteboard) throws {
        let previous = Clip.plain("already on the clipboard", from: "Test")
        precondition(Clipboard.write(previous, to: board))
        let revision = board.changeCount
        for scope in StorageScope.allCases {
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
            if scope != .session {
                do {
                    try fixture.startFirstRecording(scope)
                    preconditionFailure("An unavailable key must leave recording off")
                } catch VaultError.unavailable {}
                precondition(fixture.demo && !fixture.prefs.started && fixture.firstRecordingPrompt && fixture.timer == nil)
                keyAvailable = true
            }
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
            let expected: Set<UUID> = scope == .session ? [] : scope == .favorites ? [favorite.id] : [favorite.id, regular.id]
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
        print("First recording consent, key failure, clipboard boundary and all storage scopes passed")
    }

    @MainActor static func sequence(_ model: Controller, board: NSPasteboard) {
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
        model.advanceSequence()
        precondition(board.changeCount == revision && model.sequenceIDs == [d.id, a.id, b.id, c.id])
        model.skipSequence()
        precondition(board.changeCount == revision && model.sequenceIDs == [a.id, b.id, c.id])
        model.stopSequence()
        model.advanceSequence()
        precondition(model.sequenceSession == nil && model.sequenceIDs.isEmpty && board.changeCount == revision &&
                     model.history.clips.count == 4)
        model.prefs.paste = false
        model.appendToSequence([a.id, b.id])
        model.advanceSequence()
        precondition(board.string(forType: .string) == a.content && model.sequenceIDs == [b.id])
        model.stopSequence()
        model.prefs.paste = true
        print("Queue append, reorder, skip and end passed. Direct paste without a target left the queue and clipboard intact.")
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
        precondition(card.content == "plain Alpha\nrich Beta" && card.html == nil && card.parts?.count == 2)
        precondition(model.choose(card, copyOnly: true, plainOnly: false))
        precondition(board.pasteboardItems?.first?.string(forType: .string) == "plain Alpha" && board.pasteboardItems?.first?.data(forType: .html) == nil)
        precondition(model.lastChange == board.changeCount)
        let destination = NSTextView(frame: .zero)
        precondition(destination.readSelection(from: board) && destination.string.hasPrefix("plain Alpha"))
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

    @MainActor static func collectionAndQueueRegressions(_ board: NSPasteboard, _ archive: Archive, _ folder: URL) throws {
        let model = Controller(archive: archive)
        model.pasteboard = board
        model.demo = false
        model.prefs.storage = .session
        model.prefs.paste = false
        model.keepOpen = true
        model.history = History()
        let group = ClipGroup(name: "Work")
        model.groups = [group]
        var pinned = Clip.plain("会议记录", from: "Test")
        pinned.pinnedAt = Date()
        var manual = Clip.plain("会议安排", from: "Test")
        manual.favoriteRank = 0
        var exact = Clip.plain("huiyi", from: "Test")
        exact.favoriteRank = 1
        for var clip in [pinned,manual,exact] {
            clip.star = true
            clip.groupIDs = [group.id]
            model.history.insert(clip)
        }
        model.query = "huiyi"
        precondition(model.visible.first?.id == exact.id)
        model.tab = .group(group.id)
        precondition(model.visible.first?.id == pinned.id)
        model.tab = .favorites
        precondition(model.visible.first?.id == pinned.id)
        model.favoriteSort = .manual
        precondition(model.visible.map(\.id) == [pinned.id,manual.id,exact.id])
        model.tab = .history
        model.query = ""

        let file = folder.appendingPathComponent("available.txt")
        try Data("fixture".utf8).write(to: file)
        let pair = Clip(kind: .files, content: "pair", files: [file,folder.appendingPathComponent("missing.txt")])
        model.history.insert(pair)
        let revision = board.changeCount
        model.appendToSequence([pair.id, exact.id])
        model.advanceSequence()
        let stale = model.partialFiles!
        model.partialFiles = nil
        precondition(model.sequenceIDs.first == pair.id && board.changeCount == revision)
        model.stopSequence()
        model.appendToSequence([pair.id, exact.id])
        model.confirmPartial(stale)
        precondition(model.sequenceIDs.first == pair.id && board.changeCount == revision)
        model.advanceSequence()
        let current = model.partialFiles!
        model.partialFiles = nil
        model.confirmPartial(current)
        precondition(Clipboard.read(board, app: "", name: "test")?.files == [file])
        precondition(model.sequenceIDs == [exact.id])
        model.advanceSequence()
        precondition(model.sequenceSession == nil && board.string(forType: .string) == exact.content)
        model.feedback.hideMessage()
        print("Pinned and manual search order, partial-file queue confirmation and stale sessions passed")
    }

    @MainActor static func mixedSearchAndOCR(_ board: NSPasteboard, _ archive: Archive) {
        let model = Controller(archive: archive)
        model.demo = false
        model.keepOpen = true
        model.pasteboard = board
        model.history = History()
        model.prefs.storage = .session
        precondition(model.storageSummary.contains("内存"))
        model.locked = true
        precondition(model.storageSummary.contains("未解锁"))
        model.locked = false
        let body = "🙂 北京大学通知"
        model.history.insert(.plain(body, from: "示例"))
        model.history.insert(.plain("北京\n大学", from: "示例"))
        for key in ["bjdx", "beijing大学", "北京dx", "bei京d学", "beijingdx", "北jing大x", "bei jing dx"] {
            model.query = key
            precondition(model.visible.contains { $0.content == body }, key)
            if !key.contains(" ") {
                precondition(model.visible.count == 1, key)
                let hits = SearchText.ranges(body, query: key)
                precondition(hits.count == 1 && (body as NSString).substring(with: hits[0]) == "北京大学", key)
            }
        }
        model.query = "bjdx"
        model.history.insert(.plain("bjdx", from: "示例"))
        model.history.insert(.plain("前缀 bjdx", from: "示例"))
        precondition(model.visible.map(\.content) == ["bjdx", "前缀 bjdx", body])
        model.query = "订单bh"
        let text = "截图示例\n订单编号 1188\n无关内容\n订单编号 2299"
        let image = Clip(kind: .picture, content: "截图", recognition: .finished(text))
        model.history.insert(image)
        let hits = image.recognition.matches(for: model.query)
        precondition(model.selected?.id == image.id && hits.map(\.line) == ["订单编号 1188", "订单编号 2299"])
        model.copyMatchedLine(image, hit: hits[1])
        precondition(board.string(forType: .string) == "订单编号 2299" && board.data(forType: .html) == nil)
        let revision = board.changeCount
        model.query = "示例"
        model.copyMatchedLine(image, hit: hits[0])
        precondition(board.changeCount == revision)
        model.query = "订单bh"
        model.history.remove(image.id)
        model.copyMatchedLine(image, hit: hits[0])
        precondition(board.changeCount == revision)
        model.feedback.hideMessage()
        print("Mixed search, ranking, privacy status, OCR line picking and stale actions passed")
    }

    @MainActor static func smartContent(_ board: NSPasteboard, _ archive: Archive) {
        let model = Controller(archive: archive)
        model.demo = false
        model.keepOpen = true
        model.pasteboard = board
        model.history = History()
        model.prefs.storage = .session
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: Date())
        let yesterday = calendar.date(byAdding: .day, value: -1, to: start)!
        let image = Clip(kind: .picture, content: "480 × 320", source: "区域截图", time: yesterday,
                         recognition: .finished("重庆银行/音乐会\n费用 ￥1,280.00", codes: ["https://example.org/receipt"]))
        model.history.insert(image)
        model.history.insert(.plain("昨天的截图说明", from: "测试"))
        model.history.insert(Clip(kind: .picture, content: "照片", source: "照片", time: yesterday))
        for query in ["昨天的截图", "昨天复制的截图", "昨天 图片 cqyh", "昨日 重庆银行", "昨天的截图 yin行", "二维码", "receipt"] {
            model.query = query
            precondition(model.visible.map(\.id) == [image.id], query)
        }
        model.query = "昨天的截图 cqyh"
        precondition(image.recognition.matches(for: model.matchQuery).first?.line == "重庆银行/音乐会")
        model.kind = .text
        precondition(model.visible.isEmpty)
        model.kind = nil
        model.dateFilter = .today
        precondition(model.visible.isEmpty)
        model.dateFilter = .all
        model.query = "\"昨天\""
        precondition(model.visible.count == 1 && model.selected?.kind == .text)
        let january = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let lastMonth = SearchIntent("上个月").interval(now: january)!
        precondition(lastMonth.upperBound == january && calendar.component(.month, from: lastMonth.lowerBound) == 12)
        precondition(SearchIntent("上周").interval(now: january)!.upperBound == SearchIntent("本周").interval(now: january)!.lowerBound)
        for (text, query) in [("重庆银行", "chongqingyinhang"), ("长沙音乐", "csyy"), ("银行行长", "yh行zhang"), ("重新调研", "chongxin调yan")] {
            let matches = SearchText.ranges("🌿" + text, query: query)
            precondition(matches.first == NSRange(location: 2, length: text.utf16.count), query)
        }
        precondition(image.screenshotTitle == "重庆银行/音乐会" && image.suggestedPNG == "重庆银行-音乐会.png")
        let data = try! JSONEncoder().encode(image)
        let restored = try! JSONDecoder().decode(Clip.self, from: data)
        precondition(restored.qrCodes.isEmpty && restored.recognition == .pending && !String(decoding: data, as: UTF8.self).contains("receipt"))
        let contact = Clip.plain("电话 +86 138 0013 8000，邮箱 info@example.org，https://example.org/pay?id=13800138000。共 12.50 元。info@example.org", from: "测试")
        let fields = ExtractedField.items(in: contact)
        precondition(Set(fields.map(\.value)) == ["+86 138 0013 8000", "info@example.org", "https://example.org/pay?id=13800138000", "12.50 元"])
        let values = ExtractedField.items(in: image)
        precondition(values.map(\.value) == ["https://example.org/receipt", "￥1,280.00"])
        model.copyField(values[0], from: image)
        precondition(board.string(forType: .string) == values[0].value)
        let revision = board.changeCount
        model.history.remove(image.id)
        model.copyField(values[1], from: image)
        precondition(board.changeCount == revision)
        var secret = Clip(kind: .picture, content: "200 × 50", source: "系统截图")
        precondition(model.masksPreview(secret))
        secret.recognition = .finished("验证码 123456")
        precondition(model.masksPreview(secret) && !secret.suggestedPNG.contains("123456"))
        secret.recognition = .finished("公开活动")
        precondition(!model.masksPreview(secret))
        secret.recognition = .finished("", codes: ["WIFI:T:WPA;S:Example;P:sample;;"])
        precondition(model.masksPreview(secret))
        model.prefs.hideSensitivePreviews = false
        precondition(!model.masksPreview(secret))
        model.feedback.hideMessage()
        print("Phrase search, calendar filters, fields, QR copy, transient names and masking passed")
    }

    static func pasteHandoff() {
        var stable = PasteHandoff(target: 2, now: 1)
        precondition(stable.step(front: 1, owner: 1, now: 1.1) == .wait)
        precondition(stable.step(front: 2, owner: 1, now: 1.2) == .wait)
        var interrupted = stable
        precondition(interrupted.step(front: 3, owner: 1, now: 1.21) == .cancel)
        precondition(stable.step(front: 2, owner: 1, now: 1.22) == .send)
        var late = PasteHandoff(target: 2, now: 0)
        precondition(late.step(front: 2, owner: 1, now: 1) == .cancel)
        print("Stable target, focus interruption and timeout passed")
    }

    static func searchExcerpts() {
        let prefix = "🙂 Straße Cafe\u{301} " + String(repeating: "出行前确认事项", count: 12) + "\n"
        let variants = ["东京站旁的酒店", "东京塔", "东京市内交通卡"]
        var history = History()
        for text in variants { history.insert(.plain(prefix + text, from: "示例")) }
        for query in ["东京", "dongjing", "DJ"] {
            let results = history.search(query, tab: .history)
            precondition(results.count == variants.count)
            for item in results {
                let snippet = SearchText.snippet(item.content, query: query)
                precondition(snippet == "…" + String(item.content.dropFirst(prefix.count)))
                let hits = MatchNavigator.ranges(item.content, query)
                let expected = query == "DJ" && item.content.hasSuffix("酒店") ? ["东京", "的酒"] : ["东京"]
                precondition(hits.map { (item.content as NSString).substring(with: $0) } == expected)
                let styled = SearchText.highlight(snippet, query: query)
                let highlights = styled.runs.filter { $0.backgroundColor != nil }
                precondition(highlights.count == 1 && String(styled[highlights[0].range].characters) == "东京")
            }
        }
        let repeated = "🙂东京，东京"
        precondition(MatchNavigator.ranges(repeated, "dj").map(\.location) == [2, 5])
        precondition(MatchNavigator.ranges("东\n京", "dj").isEmpty)
        precondition(MatchNavigator.ranges("东京 dj", "dj") == [NSRange(location: 3, length: 2)])
        precondition(SearchText.snippet(prefix + "文案定稿", query: "文稿").contains("文案定稿"))
        let long = String(repeating: "a", count: 520) + "东京"
        precondition(MatchNavigator.ranges(long, "dj").isEmpty && SearchText.snippet(long, query: "东京").contains("东京"))
        print("Pinyin, initials, Unicode offsets, repeated hits and excerpt bounds passed")
    }

    @MainActor static func permissionFallback(_ board: NSPasteboard, _ archive: Archive) {
        let model = Controller(archive: archive)
        model.pasteboard = board
        model.demo = false
        model.keepOpen = true
        model.prefs.storage = .session
        model.prefs.paste = true
        model.history = History()
        var clip = Clip.plain("测试文本", from: "示例")
        clip.html = Data("<b>测试文本</b>".utf8)
        clip.pasteFormatsCapturedTogether = true
        let other = Clip.plain("第二条", from: "示例")
        model.history.insert(clip)
        model.history.insert(other)
        func request() -> PasteFallback {
            PasteFallback(id: clip.id, identity: clip.identity, plainOnly: true,
                          revision: board.changeCount, session: model.sequenceSession)
        }
        let stale = request()
        board.clearContents()
        board.setString("保留新内容", forType: .string)
        let before = board.changeCount
        model.copyAfterPermissionPrompt(stale)
        precondition(board.changeCount == before)
        model.appendToSequence([clip.id, other.id])
        let queued = request()
        model.stopSequence()
        model.appendToSequence([clip.id, other.id])
        model.copyAfterPermissionPrompt(queued)
        precondition(board.changeCount == before && model.sequenceIDs == [clip.id, other.id])
        model.copyAfterPermissionPrompt(request())
        precondition(board.string(forType: .string) == clip.content && board.data(forType: .html) == nil)
        precondition(model.prefs.directPaste && model.sequenceIDs == [other.id])
        model.stopSequence()
        let removed = request()
        model.history = History()
        model.copyAfterPermissionPrompt(removed)
        precondition(board.changeCount == removed.revision)
        model.feedback.hideMessage()
        print("Explicit one-time copy, format, changed clipboard, deleted clip and stale queue passed")
    }

    @MainActor static func basics(_ board: NSPasteboard, _ archive: Archive) throws {
        var history = History()
        for text in ["文案定稿", "今晚六点", "周一开会"] { history.insert(.plain(text, from: "Notes")) }
        precondition(history.search("文", tab: .history).map(\.content) == ["文案定稿"])
        for term in ["wenan", "WA", "文 定稿", "文稿", "wenan Notes 文本"] {
            precondition(history.search(term, tab: .history).first?.content == "文案定稿", term)
        }
        history.insert(.plain("memora", from: "Notes"))
        precondition(history.search("mmra", tab: .history).first?.content == "memora")
        history.insert(.plain("无关条目", from: "文案"))
        precondition(history.search("文案", tab: .history).first?.content == "文案定稿")
        history.clips[0].memo = "联络方式"
        precondition(history.search("llfs", tab: .history).first?.content == "无关条目")
        history.clips[0].memo = nil
        precondition(history.search("llfs", tab: .history).isEmpty)
        let longText = String(repeating: "x", count: 900) + "深处"
        history.insert(.plain(longText, from: "Notes"))
        precondition(history.search("深处", tab: .history).first?.content == longText)
        print("Chinese literal, pinyin, initials, fuzzy, memo invalidation and full-text ranking passed")

        func put(_ rows: [(String, String?)]) {
            let items = rows.map { text, url -> NSPasteboardItem in
                let item = NSPasteboardItem()
                precondition(item.setString(text, forType: .string))
                if let url { precondition(item.setString(url, forType: .URL)) }
                return item
            }
            board.clearContents()
            precondition(board.writeObjects(items))
        }
        let url = "https://example.org/doc"
        let longURL = url + String(repeating: "a", count: 524288 - url.utf8.count)
        put([(longURL, nil)])
        precondition(Clipboard.read(board, app: "", name: "test")?.content == longURL)
        let shorter = String(longURL.prefix(307200))
        put([(shorter, shorter), ("next", nil)])
        let links = Clipboard.read(board, app: "", name: "test")!
        precondition(links.validPayload && Clipboard.write(links, to: board))
        precondition(board.pasteboardItems?.first?.string(forType: .URL) == shorter)
        put([(String(repeating: "b", count: 250000), shorter)])
        precondition(Clipboard.read(board, app: "", name: "test") == nil)
        for first in [true,false] {
            let image = NSPasteboardItem()
            let text = NSPasteboardItem()
            precondition(image.setData(Data([0,1,2]), forType: .png))
            precondition(text.setString("Keep me", forType: .string))
            board.clearContents()
            precondition(board.writeObjects(first ? [image,text] : [text,image]))
            var warning = ""
            let clip = Clipboard.read(board, app: "", name: "test", partial: { warning = $0 })
            precondition(clip?.content == "Keep me" && clip?.companionImage == nil && !warning.isEmpty)
        }
        board.clearContents()
        precondition(board.setData(Data([0,1,2]), forType: .png))
        precondition(Clipboard.read(board, app: "", name: "test") == nil)
        print("Shared URL budget, distinct labels and text fallback for either image order passed")
        put([("项目文档", url)])
        let link = Clipboard.read(board, app: "", name: "test")!
        precondition(link.content == url && link.linkLabel == "项目文档" && Clipboard.write(link, to: board))
        precondition(board.string(forType: .string) == "项目文档" && board.string(forType: .URL) == url)
        precondition(Clipboard.read(board, app: "", name: "test")?.identity == link.identity)
        put([("项目文档", url + "2")])
        precondition(Clipboard.read(board, app: "", name: "test")?.identity != link.identity)
        let rows: [(String, String?)] = [("张三", nil), ("上海", nil), ("周一", url)]
        put(rows)
        let grouped = Clipboard.read(board, app: "", name: "test")!
        precondition(grouped.parts?.count == 3 && grouped.content == "张三\n上海\n周一")
        precondition(grouped.identity != Clip.plain(grouped.content, from: "test").identity)
        precondition(Clipboard.write(grouped, to: board, plainOnly: true) && board.string(forType: .string) == grouped.content)
        let value = LibrarySnapshot(clips: [grouped, link], groups: [])
        let data = try PortableBackup.encode(value, password: "fixture-12345")
        let restored = try PortableBackup.decode(data, password: "fixture-12345")
        precondition(restored.clips.map(\.identity) == value.clips.map(\.identity))
        precondition(Clipboard.write(restored.clips[0], to: board))
        precondition(board.pasteboardItems?.compactMap { $0.string(forType: .string) } == rows.map(\.0))
        precondition(board.pasteboardItems?.last?.string(forType: .URL) == url)
        put([("普通内容", nil), ("123456", nil)])
        precondition(Clipboard.read(board, app: "", name: "test")!.containsSensitiveText)
        var oversize = Clip.plain("正文", from: "test")
        oversize.pasteFormatsCapturedTogether = true
        oversize.html = Data(repeating: 0, count: 2 * 1024 * 1024 + 1)
        precondition(Clipboard.write(oversize, to: board))
        var warning = ""
        let fallback = Clipboard.read(board, app: "", name: "test", partial: { warning = $0 })
        precondition(fallback?.formatLimited == true && !warning.isEmpty && fallback?.content == "正文")
        print("Grouped copy, URL labels, format limits, sensitive parts and portable restore passed")

        let model = Controller(archive: archive)
        model.pasteboard = board
        let before = board.changeCount
        model.record()
        precondition(model.firstRecordingPrompt && model.demo && !model.recording && board.changeCount == before)
        try model.startFirstRecording(.favorites, resume: false, direct: false)
        precondition(model.prefs.storage == .favorites && model.recording && model.history.clips.isEmpty)
        model.setCapture(.link, enabled: false)
        precondition(!model.prefs.accepts(link) && !model.prefs.accepts(grouped))
        precondition(Clipboard.write(link, to: board))
        model.poll()
        precondition(model.history.clips.isEmpty)
        model.setCapture(.picture, enabled: false)
        precondition(!model.canRecordScreenshot(from: "test"))
        precondition(Clipboard.write(Clip.plain("regular", from: "test"), to: board))
        model.poll()
        precondition(model.history.clips.first?.content == "regular")
        model.favorite(model.history.clips[0])
        precondition(model.writer.flush())
        model.record()
        let paused = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(model.prefs))
        let next = Controller(archive: archive)
        next.pasteboard = board
        next.restore(paused)
        next.restoreRecording()
        precondition(!next.prefs.shouldResume && !next.recording && !next.prefs.records(.link))
        precondition(next.history.clips.first?.star == true)
        next.record()
        precondition(next.recording && !next.prefs.shouldResume)
        next.record()
        next.clearHistory()
        model.feedback.hideMessage()
        next.feedback.hideMessage()
        print("First-use consent, scoped archive, type controls and pause across restart passed")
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
        let richItem = NSPasteboardItem()
        let imageItem = NSPasteboardItem()
        let textItem = NSPasteboardItem()
        precondition(richItem.setData(html, forType: .html) && imageItem.setData(png, forType: .png))
        precondition(textItem.setString("第二段", forType: .string))
        board.clearContents()
        precondition(board.writeObjects([richItem, imageItem, textItem]))
        let group = Clipboard.read(board, app: "", name: "test")!
        precondition(group.parts?.count == 3 && Clipboard.write(group, to: board))
        let output = board.pasteboardItems!
        precondition(output[0].data(forType: .html) == html && output[1].data(forType: .png) == png)
        precondition(output[2].string(forType: .string) == "第二段" && output[2].data(forType: .html) == nil)
        var preferences = Preferences()
        preferences.ignoredKinds = [.picture]
        precondition(!preferences.accepts(group) && !preferences.accepts(mixed))
        precondition(Clipboard.write(mixed, to: board))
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
        precondition(model.choose(mixed, copyOnly: true, plainOnly: true))
        precondition(board.string(forType: .string) == mixed.content && board.data(forType: .html) == nil && board.data(forType: .png) == nil)
        let revision = board.changeCount
        precondition(!model.choose(first))
        precondition(board.changeCount == revision && model.pendingPaste == nil)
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
        model.clearHistory()
        let old = Clip.plain("old", from: "App")
        model.insertClip(old)
        let stale = model.planStorageChange(to: .favorites)!
        model.prepareClear()
        let b = Clip.plain("new", from: "test")
        model.insertClip(b)
        model.confirmClearHistory()
        model.setStorage(stale.target, reviewed: stale.review)
        precondition(model.history.clips.count == 2 && model.prefs.storage == .all)
        precondition(model.writer.flush())
        let saved = try archive.load()
        precondition(saved.count == 2)
        let favorites = model.planStorageChange(to: .favorites)!
        precondition(favorites.destructive && favorites.review.records.count == 2)
        model.setStorage(favorites.target, reviewed: favorites.review)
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
        precondition(model.recoverySummary.contains("保存 1 条，仅本次可用 1 条"))
        let restored = try archive.load()
        precondition(restored.contains { $0.id == c.id } && !restored.contains { $0.id == extra.id })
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
