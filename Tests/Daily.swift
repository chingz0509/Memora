import AppKit
import CryptoKit

@main struct DailyTests {
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        let archive = Archive(url: folder.appendingPathComponent("mock.enc")) { _ in key }
        let model = Controller(archive: archive)
        model.pasteboard = board
        model.panel = Tray(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        let old = Data(#"{"started":true,"persist":false,"days":7,"limit":100,"resume":false,"paste":false,"shortcut":0,"excluded":{}}"#.utf8)
        let prefs = try JSONDecoder().decode(Preferences.self, from: old)
        precondition(prefs.silentLaunch == nil && prefs.pauseUntil == nil)
        let initial = board.changeCount
        model.prefs.silentLaunch = true
        model.startEditing(model.visible[1])
        model.copyPNG(model.visible[0])
        model.pause(until: Date().addingTimeInterval(100))
        precondition(model.shouldRevealAtLaunch && model.draft == nil && board.changeCount == initial && model.resumeTimer == nil)
        model.restore(prefs)
        precondition(model.shouldRevealAtLaunch)
        model.prefs.silentLaunch = true
        precondition(!model.shouldRevealAtLaunch)
        model.locked = true
        precondition(model.shouldRevealAtLaunch)
        model.locked = false

        let a = Clip(kind: .text, content: "sample A", star: true)
        let b = Clip(kind: .text, content: "sample B", work: true)
        let c = Clip.plain("sample C", from: "Example")
        let link = Clip.plain("https://example.org/sample", from: "Example")
        for item in [link,c,b,a] { model.insertClip(item) }
        model.kind = .text
        model.query = "sample"
        model.tab = .favorites
        precondition(model.visible.map(\.id) == [a.id])
        model.tab = .work
        precondition(model.visible.map(\.id) == [b.id])
        model.tab = .history
        precondition(model.visible.map(\.id) == [a.id, b.id, c.id])
        model.click(a, modifiers: [])
        model.click(c, modifiers: .command)
        precondition(model.markedIDs == [a.id,c.id])
        model.click(c, modifiers: .command)
        precondition(model.markedIDs == [a.id])
        model.endSelection()
        model.click(a, modifiers: [])
        model.click(c, modifiers: .shift)
        precondition(model.markedIDs.count == 3)
        model.requestDeletion()
        precondition(model.deletion?.protectedCount == 2)
        model.deletion = nil
        precondition(model.history.clips.count == 4)
        model.query = "sample A"
        precondition(!model.selecting && model.markedIDs.isEmpty)
        model.query = "sample"
        model.setPersistence(true)
        model.beginSelection()
        model.markAll()
        model.requestDeletion()
        let confirmed = model.deletion!
        let incoming = Clip.plain("sample D", from: "Example")
        model.insertClip(incoming)
        model.confirmDeletion(confirmed)
        precondition(model.history.clips.map(\.id) == [incoming.id,link.id])
        precondition(!model.selecting && model.writer.flush())
        let stored = try archive.load()
        precondition(stored.map(\.id) == [incoming.id,link.id])
        model.setPersistence(false)
        print("Filtered groups, command and shift selection, cancel, protected count and persisted deletion passed")

        model.prefs.paste = true
        model.startEditing(incoming)
        precondition(model.draft == incoming.content)
        model.draft = "edited\nsecond line"
        model.copyDraft()
        precondition(model.draft == nil && board.string(forType: .string) == "edited\nsecond line")
        precondition(model.history.clips.first?.content == incoming.content && model.feedback.message == "已复制")
        let urls = ["one file", "两行"].map { folder.appendingPathComponent($0) }
        let files = Clip(kind: .files, content: "missing", files: urls)
        model.copyPaths(files)
        precondition(board.string(forType: .string) == urls.map(\.path).joined(separator: "\n"))
        model.accessFiles(files, reveal: true)
        precondition(model.note.contains("找不到"))
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        bitmap.bitmapData?.initialize(repeating: 255, count: bitmap.bytesPerRow * 2)
        let tiff = bitmap.representation(using: .tiff, properties: [:])!
        let photo = Clip(kind: .picture, content: "2 × 2", image: tiff, recognition: .finished("OCR"))
        precondition(photo.editableText == "OCR")
        model.copyPNG(photo)
        let png = board.data(forType: .png)!
        precondition(png.starts(with: [137,80,78,71]) && NSBitmapImageRep(data: png)?.pixelsWide == 2)
        precondition(Clip(kind: .picture, content: "", image: png).pngData == png)
        let exported = folder.appendingPathComponent("test.png")
        let change = board.changeCount
        model.exportPNG(photo, to: exported)
        let savedPNG = try Data(contentsOf: exported)
        precondition(savedPNG == png && board.changeCount == change)
        model.exportPNG(photo, to: folder.appendingPathComponent("missing/test.png"))
        precondition(model.feedback.message?.contains("保存失败") == true)
        model.feedback.hideMessage()
        print("Demo isolation, draft copy, path copy, missing originals, OCR and TIFF to PNG passed")

        precondition(!model.prefs.recordsAtLaunch && Preferences().recordsAtLaunch)
        model.prefs.resume = true
        model.restoreRecording()
        precondition(model.recording)
        model.pause(until: Date().addingTimeInterval(0.35))
        precondition(!model.recording && model.timer == nil && model.resumeTimer != nil && model.prefs.resume)
        precondition(!model.canRecordScreenshot(from: "example"))
        precondition(Clipboard.write(Clip.plain("paused", from: "test"), to: board))
        for _ in 0..<100 where !model.recording { try await Task.sleep(for: .milliseconds(20)) }
        model.poll()
        precondition(model.recording && model.resumeTimer == nil && model.prefs.pauseUntil == nil)
        precondition(model.history.clips.count == 2)
        model.feedback.hideMessage()
        model.pause(until: Date().addingTimeInterval(300))
        let saved = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(model.prefs))
        model.record()
        precondition(model.recording && model.resumeTimer == nil && model.prefs.resume)
        model.record()
        precondition(!model.recording && model.prefs.resume && !model.prefs.recordsAtLaunch)
        precondition(model.feedback.message?.contains("直到你手动继续") == true)
        let next = Controller(archive: archive)
        next.pasteboard = board
        next.restore(saved)
        next.restoreRecording()
        precondition(!next.shouldRevealAtLaunch && next.resumeTimer != nil && !next.recording)
        next.remainPaused()
        precondition(!next.recording && next.prefs.resume && !next.prefs.recordsAtLaunch && next.resumeTimer == nil)
        var noResume = saved
        noResume.resume = false
        next.restore(noResume)
        next.restoreRecording()
        precondition(!next.recording && next.resumeTimer == nil && next.prefs.pauseUntil == nil)
        model.clearHistory()
        model.prefs.paste = false
        precondition(model.prefs.appLock == nil && model.prefs.filterSensitive == nil && model.clearTimer == nil)
        for input in ["验证码：384215", "987654", "Password: example", "api_key=dummy", "-----BEGIN PRIVATE KEY-----", "OTP 1234"] {
            precondition(SensitiveText.matches(input), "missed sample")
        }
        precondition(!SensitiveText.matches("2026 年度报告"))
        model.quickPause()
        precondition(model.recording && model.prefs.recordsAtLaunch && model.feedback.message == "已继续记录")
        precondition((model.timer?.timeInterval ?? 1) < 0.04)
        // Exercise the actual timer, without manually calling poll().
        for i in 0..<6 {
            precondition(Clipboard.write(Clip.plain("burst \(i)", from: "Test"), to: board))
            try await Task.sleep(for: .milliseconds(80))
        }
        precondition(model.history.clips.map(\.content) == (0..<6).reversed().map { "burst \($0)" })
        model.clearHistory()
        print("Fast first poll, rapid copies, and explicit pause/resume startup status passed")
        model.prefs.filterSensitive = true
        model.prefs.autoClearSeconds = 30
        board.clearContents()
        board.setString("ignored", forType: .string)
        board.setString("private", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        model.poll()
        precondition(model.clearRevision == nil && model.history.clips.isEmpty)
        model.toggleSkip()
        precondition(model.recording && model.skipNext)
        _ = Clipboard.write(Clip.plain("one", from: "Test"), to: board)
        model.poll()
        precondition(!model.skipNext && model.history.clips.isEmpty)
        _ = Clipboard.write(Clip.plain("123456", from: "Test"), to: board)
        model.poll()
        precondition(model.history.clips.isEmpty && model.clearRevision == board.changeCount)
        _ = Clipboard.write(Clip.plain("new", from: "Test"), to: board)
        model.runAutoClear()
        precondition(board.string(forType:.string) == "new")
        model.poll()
        precondition(model.history.clips.count == 1 && model.clearTimer != nil)
        model.clearTimer?.fire()
        precondition(board.string(forType:.string) == nil && model.history.clips.count == 1)
        model.quickPause()
        precondition(!model.recording)
        let live = model.history.clips[0]
        model.choose(live, copyOnly: true)
        precondition(model.clearRevision == board.changeCount)
        model.cancelAutoClear()
        model.runAutoClear()
        precondition(board.string(forType:.string) == "new")
        model.prefs.privacyKeys = true
        model.setCombination(RecordedKey.make(code:35, flags:[.command,.option,.control])!, preset:nil, forCapture:false)
        precondition(!model.keyHint.isEmpty && model.prefs.customPanelKey == nil)

        model.setAppLock(true)
        precondition(model.prefs.appLock != true)
        model.simulatedAuthentication = true
        model.setAppLock(true)
        precondition(model.prefs.appLock == true && model.interfaceLocked)
        model.simulatedAuthentication = false
        model.show()
        model.openSettings()
        model.clearHistory()
        precondition(model.history.clips.count == 1)
        precondition(!model.panel.isVisible && model.settingsWindow == nil && !model.choose(live))
        model.simulatedAuthentication = true
        model.requestAccess { }
        precondition(!model.interfaceLocked)
        model.sequenceIDs = [live.id]
        model.lockNow()
        precondition(model.interfaceLocked && model.sequenceIDs.isEmpty)
        model.setAppLock(false)
        precondition(!model.interfaceLocked && model.prefs.appLock == false)
        print("Simulated authentication gate, quick pause, skip once, sensitive text and revision-bound auto-clear passed")

        model.setStorage(.all)
        model.applyCleanup(model.planLimits(HistoryLimits(count: 100, capacityMiB: 64, days: 0))!)
        var aged = Clip.plain("old", from:"Test")
        aged.time = Date().addingTimeInterval(-400*86400)
        model.insertClip(aged)
        model.pruneHistory()
        precondition(model.history.clips.count == 2 && model.prefs.days == 0)
        model.applyCleanup(model.planLimits(HistoryLimits(count: 100, capacityMiB: 64, days: 121))!)
        precondition(model.history.clips.count == 1 && model.prefs.days == 121)
        model.favorite(live)
        model.setExpiry(live, date: Date().addingTimeInterval(3600))
        precondition(model.deadlineTimer != nil && model.writer.flush())
        let fromDisk = try archive.load()
        precondition(fromDisk.first?.expiresAt != nil)
        model.setExpiry(live, date: nil)
        precondition(model.deadlineTimer == nil)
        model.setExpiry(live, date: Date().addingTimeInterval(0.2))
        let expiring = model.exportSnapshot(onlyStars: false)
        for _ in 0..<100 where !model.history.clips.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        precondition(model.history.clips.isEmpty && model.writer.flush())
        try model.mergeLibrary(expiring)
        precondition(model.history.clips.isEmpty && board.string(forType:.string) == "new")
        model.feedback.hideMessage()
        print("Custom days, indefinite retention, protected clip deadline, disk, cancellation and expired restore passed")
        print("Legacy settings, silent launch, timed pause, early resume, restart and privacy boundary passed")
    }
}
