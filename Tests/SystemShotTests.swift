import AppKit

@main struct SystemShotTests {
    static func mark(_ url: URL, value: Any = true) throws {
        let bytes = try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
        let result = bytes.withUnsafeBytes {
            setxattr(url.path, SystemShot.marker, $0.baseAddress, bytes.count, 0, 0)
        }
        precondition(result == 0, "Setting the test screenshot marker failed")
    }

    @MainActor static func main() async throws {
        setbuf(stdout, nil)
        _ = NSApplication.shared
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: directory) }
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        precondition(board.setString("untouched", forType: .string))
        let archive = Archive(url: directory.appendingPathComponent("history.enc")) { _ in throw VaultError.unavailable }
        let model = Controller(archive: archive)
        model.pasteboard = board
        model.history = History()
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 900, pixelsHigh: 200, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 900, height: 200).fill()
        ("MEMORA  2026" as NSString).draw(at: NSPoint(x: 50, y: 55),
            withAttributes: [.font: NSFont.systemFont(ofSize: 74), .foregroundColor: NSColor.black])
        NSGraphicsContext.restoreGraphicsState()
        let data = rep.representation(using: .png, properties: [:])!
        func create(_ name: String, marked: Bool = true) throws -> URL {
            let url = directory.appendingPathComponent(name)
            try data.write(to: url)
            if marked { try mark(url) }
            return url
        }
        let old = try create("before.png")
        model.prefs.screenshotDirectory = directory.path
        model.recording = true
        model.refreshSystemShots()
        precondition(model.systemShots == nil && model.prefs.collectScreenshots != true)
        model.prefs.collectScreenshots = true
        model.refreshSystemShots()
        precondition(model.systemShots == nil, "Demo must never watch a folder")
        model.demo = false
        try await Task.sleep(for: .milliseconds(100))
        model.refreshSystemShots()
        precondition(model.systemShots != nil, "Cannot start isolated monitor")
        let start = Date()
        try await Task.sleep(for: .milliseconds(220))
        precondition(SystemShot.read(path: old.path, after: start, allowed: true) == nil)
        try manager.moveItem(at: old, to: directory.appendingPathComponent("renamed.png"))
        let unmarked = try create("Screenshot 2026.png", marked: false)
        precondition(SystemShot.read(path: unmarked.path, after: start, allowed: true) == nil)
        let invalid = try create("invalid.png", marked: false)
        try mark(invalid, value: false)
        precondition(SystemShot.read(path: invalid.path, after: start, allowed: true) == nil)
        let nested = directory.appendingPathComponent("nested", isDirectory: true)
        try manager.createDirectory(at: nested, withIntermediateDirectories: false)
        let nestedImage = try create("nested/nested.png")
        let link = directory.appendingPathComponent("link.png")
        try manager.createSymbolicLink(at: link, withDestinationURL: nestedImage)
        precondition(SystemShot.read(path: link.path, after: start, allowed: true) == nil)
        try await Task.sleep(for: .milliseconds(750))
        precondition(model.history.clips.isEmpty)
        print("Off by default, demo, existing files, filename lookalikes, invalid markers, subfolders and symlinks passed")
        let image = try create("截屏.png", marked: false)
        try await Task.sleep(for: .milliseconds(500))
        try mark(image, value: "1")
        precondition(SystemShot.read(path: image.path, after: start, allowed: false)?.clip == nil)
        precondition(SystemShot.read(path: image.path, after: start, allowed: true)?.clip?.image == data)
        for _ in 0..<70 where model.history.clips.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        guard let clip = model.history.clips.first else { fatalError("No event for a new screenshot: \(model.screenshotWarning)") }
        precondition(clip.source == "系统截图" && clip.image == data)
        for _ in 0..<600 where model.recognizing { try await Task.sleep(for: .milliseconds(100)) }
        precondition(model.history.search("系统截图 MEMORA", tab: .history).count == 1)
        try manager.moveItem(at: image, to: directory.appendingPathComponent("again.png"))
        try await Task.sleep(for: .milliseconds(600))
        precondition(model.history.clips.count == 1 && model.history.clips.first?.id == clip.id)
        print("Live event, delayed metadata, OCR search and duplicate rename passed")
        model.recording = false
        model.refreshSystemShots()
        precondition(model.systemShots == nil)
        _ = try create("paused.png")
        try await Task.sleep(for: .milliseconds(150))
        model.recording = true
        model.refreshSystemShots()
        let queued = try create("queued.png", marked: false)
        try await Task.sleep(for: .milliseconds(350))
        model.clearHistory()
        try mark(queued)
        try await Task.sleep(for: .milliseconds(850))
        precondition(model.history.clips.isEmpty)
        model.prefs.screenshotDirectory = directory.appendingPathComponent("missing").path
        model.refreshSystemShots()
        precondition(model.systemShots == nil && !model.screenshotWarning.isEmpty)
        model.prefs.screenshotDirectory = nested.path
        model.refreshSystemShots()
        precondition(model.systemShots != nil && model.screenshotWarning.isEmpty)
        let jpg = nested.appendingPathComponent("new.jpg")
        try rep.representation(using: .jpeg, properties: [:])!.write(to: jpg)
        try mark(jpg)
        for _ in 0..<50 where model.history.clips.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        precondition(model.history.clips.first?.image?.starts(with: [137,80,78,71]) == true)
        model.prefs.collectScreenshots = false
        model.refreshSystemShots()
        precondition(model.systemShots == nil && board.string(forType: .string) == "untouched")
        let stillPresent = try Data(contentsOf: unmarked)
        precondition(stillPresent == data)
        print("Pause, clear, folder changes, JPEG normalization, original files and clipboard passed")

        model.setRecording(false)
        model.clearHistory()
        let recoverable = directory.appendingPathComponent("recoverable", isDirectory: true)
        model.prefs.screenshotDirectory = recoverable.path
        model.prefs.collectScreenshots = true
        model.setRecording(true)
        defer { model.setRecording(false) }
        precondition(model.systemShots == nil && !model.screenshotWarning.isEmpty)
        try manager.createDirectory(at: recoverable, withIntermediateDirectories: false)
        _ = try create("recoverable/during-outage.png")
        for _ in 0..<60 where model.systemShots == nil { try await Task.sleep(for: .milliseconds(100)) }
        precondition(model.systemShots != nil && model.screenshotWarning.isEmpty, "An available custom folder should recover without a click")

        try manager.moveItem(at: recoverable, to: directory.appendingPathComponent("moved"))
        for _ in 0..<50 where model.screenshotWarning.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        precondition(model.systemShots == nil && !model.screenshotWarning.isEmpty, "A moved root should invalidate its monitor")
        try manager.createDirectory(at: recoverable, withIntermediateDirectories: false)
        _ = try create("recoverable/before-restart.png")
        for _ in 0..<60 where model.systemShots == nil { try await Task.sleep(for: .milliseconds(100)) }
        precondition(model.systemShots != nil && model.screenshotWarning.isEmpty, "A replacement at the same path should get a new monitor")
        try await Task.sleep(for: .milliseconds(500))
        precondition(model.history.clips.isEmpty, "Recovery should not backfill files from the outage")
        _ = try create("recoverable/after-restart.png")
        for _ in 0..<50 where model.history.clips.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        precondition(model.history.clips.count == 1 && model.history.clips.first?.image == data)
        precondition(board.string(forType: .string) == "untouched")
        print("An unavailable or replaced screenshot folder recovers without a click or backfill")
    }
}
