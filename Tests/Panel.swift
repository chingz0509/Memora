import SwiftUI
import CryptoKit

// Exercise the real event loop without registering a hotkey or using the system clipboard.
@main struct PanelTest {
    @MainActor static func testReliability(_ model: Controller, board: NSPasteboard) async {
        model.demo = false
        model.clearHistory()
        model.dismiss()
        let first = Clip.plain("match A", from: "test")
        let second = Clip.plain("match B", from: "test")
        precondition(Clipboard.write(first, to: board))
        model.record()
        precondition(model.recording && model.timer != nil)
        model.poll()
        precondition(model.history.clips.isEmpty)
        for i in 0..<8 {
            precondition(Clipboard.write(Clip.plain("burst-\(i)", from: "test"), to: board))
            try? await Task.sleep(for: .milliseconds(150))
        }
        precondition(model.history.clips.map(\.content) == (0..<8).reversed().map { "burst-\($0)" })
        precondition(model.timer!.timeInterval < 0.06)
        board.clearContents()
        model.poll()
        precondition(board.setString("delayed", forType: .string))
        model.poll()
        precondition(model.history.clips.first?.content == "delayed")
        board.clearContents()
        model.poll()
        model.clearHistory()
        model.poll()
        precondition(model.history.clips.isEmpty)
        print("Delayed writer and cancellation of pending reads passed")
        precondition(Clipboard.write(first, to: board))
        let count = board.changeCount
        model.clearHistory()
        model.poll()
        precondition(model.history.clips.isEmpty && board.changeCount == count)
        precondition(Clipboard.write(second, to: board))
        model.show()
        precondition(model.selected?.content == second.content)
        model.insertClip(first)
        model.query = "match"
        model.select(1)
        let chosen = model.selected!.id
        model.insertClip(.plain("unrelated", from: "test"))
        precondition(model.selected?.id == chosen && model.index == 1)
        model.insertClip(.plain("match C", from: "test"))
        precondition(model.selected?.id == chosen && model.index == 2)
        model.togglePreview()
        model.insertClip(.plain("match D", from: "test"))
        precondition(model.previewing && model.selected?.id == chosen && model.index == 3)
        model.closePreview()
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let before = board.changeCount
        model.choose(Clip(kind: .files, content: "missing", files: [missing]))
        precondition(model.panel.isVisible && board.changeCount == before && model.note.contains("找不到原文件"))
        precondition(Clipboard.write(Clip.plain("pending", from: "test"), to: board))
        model.choose(model.selected!, copyOnly: true)
        precondition(model.pendingPaste == nil)
        model.poll()
        precondition(model.history.clips.first?.content == "pending" && board.string(forType: .string) == second.content)
        precondition(model.feedback.message == "已复制")
        model.destination = nil
        let unchanged = board.changeCount
        precondition(!model.choose(first) && board.changeCount == unchanged && model.pendingPaste == nil)
        model.feedback.hideMessage()
        model.record()
        precondition(!model.recording && model.timer == nil)
        model.clearHistory()
        model.show()
        print("8/8 private copies at 150 ms, clear boundary, pending copy, stable selection and clipboard unchanged when paste has no target")
    }

    @MainActor static func testSaveFailure() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        var canSave = true
        let archive = Archive(url: folder.appendingPathComponent("test.enc")) { _ in
            guard canSave else { throw VaultError.unavailable }
            return key
        }
        let model = Controller(archive: archive)
        model.restore(Preferences(started: true))
        precondition(!model.locked)
        canSave = false
        model.insertClip(.plain("retry", from: "test"))
        precondition(!model.writer.flush())
        for _ in 0..<50 where !model.saveFailed { try await Task.sleep(for: .milliseconds(20)) }
        precondition(model.saveFailed && !model.storageMessage.isEmpty && model.feedback.message != nil)
        model.feedback.hideMessage()
        canSave = true
        model.persistHistory()
        precondition(model.writer.flush())
        for _ in 0..<50 where model.saveFailed { try await Task.sleep(for: .milliseconds(20)) }
        let saved = try archive.load()
        precondition(!model.saveFailed && model.storageMessage.isEmpty && saved.first?.content == "retry")
        print("Save failure feedback and retry passed")
    }

    @MainActor static func testImage() -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1080, pixelsHigh: 200,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 1080, height: 200).fill()
        ("东京旅行  MEMORA  2026" as NSString).draw(at: NSPoint(x: 40, y: 48),
            withAttributes: [.font: NSFont.systemFont(ofSize: 76), .foregroundColor: NSColor.black])
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }

    @MainActor static func testCapture(_ model: Controller, board: NSPasteboard, photo: Clip) async {
        func waitForSelector() async {
            for _ in 0..<100 where model.screenshot.active {
                try? await Task.sleep(for: .milliseconds(50))
            }
            precondition(!model.screenshot.active)
        }
        let oldData = Data(#"{"started":true,"persist":true,"days":7,"limit":100,"resume":false,"paste":false,"shortcut":1,"excluded":{}}"#.utf8)
        let prefs = try! JSONDecoder().decode(Preferences.self, from: oldData)
        precondition(prefs.captureKey.0 == "⌥⌘A" && prefs.storage == .all)
        precondition(prefs.collectScreenshots != true && prefs.screenshotDirectory == nil)
        model.clearHistory()
        model.recording = true
        model.prefs.excluded["test.excluded"] = "Excluded"
        precondition(!model.canRecordScreenshot(from: "test.excluded"))
        precondition(!model.canRecordScreenshot(from: "com.agilebits.onepassword"))
        precondition(model.canRecordScreenshot(from: "test.allowed"))
        model.lastChange = board.changeCount
        let before = board.changeCount
        model.show()
        model.beginRegionCapture {
            precondition(!model.panel.isVisible)
            return .cancelled
        }
        precondition(model.screenshot.active)
        model.beginRegionCapture { fatalError("Concurrent capture") }
        await waitForSelector()
        precondition(model.panel.isVisible && board.changeCount == before && model.history.clips.isEmpty)
        model.beginRegionCapture {
            precondition(Clipboard.write(photo, to: board))
            model.poll()
            precondition(model.history.clips.isEmpty)
            return .copied
        }
        await waitForSelector()
        guard let shot = model.history.clips.first else { fatalError("Screenshot was not recorded") }
        precondition(shot.source == "区域截图" && shot.identity == photo.identity && !model.panel.isVisible)
        model.poll()
        precondition(model.history.clips.count == 1 && model.history.clips.first?.id == shot.id)
        for _ in 0..<1800 where model.recognizing { try? await Task.sleep(for: .milliseconds(100)) }
        precondition(model.history.search("截图 东京 MEMORA", tab: .history).count == 1)
        model.clearHistory()
        let excludedChange = board.changeCount
        precondition(Clipboard.write(photo, to: board))
        _ = model.finishScreenshot(after: excludedChange, allowed: false)
        model.poll()
        precondition(model.history.clips.isEmpty && !model.recognizing)
        model.recording = false
        model.beginRegionCapture {
            precondition(Clipboard.write(photo, to: board))
            return .copied
        }
        await waitForSelector()
        precondition(board.data(forType: .png) == photo.image && model.history.clips.isEmpty && !model.recognizing)
        model.feedback.hideMessage()
        print("Region selection, cancellation, shortcut migration, OCR, pause, exclusions and deduplication passed")
    }

    @MainActor static func testSearchLayout(_ model: Controller) {
        func searchField(in view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.stringValue == "预算" { return field }
            for child in view.subviews {
                if let field = searchField(in: child) { return field }
            }
            return nil
        }

        model.history = History()
        model.sourceFilter = "Microsoft Visual Studio Code"
        for index in 1...100 {
            model.history.insert(.plain("预算表 \(index)", from: model.sourceFilter!))
        }
        model.query = "预算"
        model.index = 99
        // Check both the resume label and the preview action at toolbar breakpoints.
        let widths: [CGFloat] = [620, 660, 730, 780, 850, 960, 1040, 1120, 1160, 1190]
        for width in widths {
            for recording in [false, true] {
                model.recording = recording
                checkLayout(width)
            }
        }
        model.recording = false
        print("Search input with long app name and three-digit position passed at \(widths.count) widths, paused and recording")

        func checkLayout(_ width: CGFloat) {
            let height = Controller.shelfHeight
            let root = Shelf(model: model).frame(width: width, height: height)
            let host = NSHostingView(rootView: root)
            let bounds = NSRect(x: 0, y: 0, width: width, height: height)
            let window = NSWindow(contentRect: bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            guard let field = searchField(in: host) else { fatalError("Missing search field") }
            precondition(field.frame.width >= 90 && !window.isVisible, "Search collapsed at \(width), recording: \(model.recording)")
        }
    }

    @MainActor static func testOffscreen(_ model: Controller, board: NSPasteboard) {
        // Leave the app delegate unset so launch cannot show the tray or claim focus.
        let frame = Controller.panelFrame(in: NSRect(x: 0, y: 0, width: 1280, height: 800))
        let panel = Tray(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        model.panel = panel
        model.demo = false
        model.history = History()
        for i in (1...10).reversed() {
            model.history.insert(.plain("item \(i)", from: i.isMultiple(of: 2) ? "Even" : "Odd"))
        }
        let host = NSHostingView(rootView: Shelf(model: model))
        host.sizingOptions = []
        panel.contentView = host
        host.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
        precondition(host.bounds.size == frame.size)
        model.query = "Even"
        let before = board.changeCount
        model.chooseNumber(8)
        precondition(board.changeCount == before)
        model.chooseNumber(1)
        precondition(model.selected?.content == "item 4" && board.changeCount == before && model.pendingPaste == nil)
        precondition(!panel.isVisible && !panel.isKeyWindow && !NSApp.windows.contains(where: { $0.isVisible }))
        testSearchLayout(model)
        print("Offscreen panel layout and filtered shortcuts passed. Foreground interaction tests skipped.")
    }

    @MainActor static func main() {
        setbuf(stdout, nil)
        #if ISOLATED_TESTS
        let app = IsolatedApplication.shared
        #else
        let app = NSApplication.shared
        #endif
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        let archive = Archive(url: folder.appendingPathComponent("samples.enc")) { _ in key }
        let model = Controller(archive: archive)
        let board = NSPasteboard.withUniqueName()
        model.pasteboard = board
        guard CommandLine.arguments.contains("--interactive") else {
            testOffscreen(model, board: board)
            board.releaseGlobally()
            return
        }
        #if ISOLATED_TESTS
        IsolatedWindows.configure(app)
        #else
        app.setActivationPolicy(.accessory)
        #endif
        app.delegate = model
        Task { @MainActor in
            func settle() async {
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
            for _ in 0..<20 where model.panel?.isVisible != true || model.settlingPanel {
                await settle()
            }
            guard let panel = model.panel, panel.isVisible else {
                print("Timed out waiting for initial panel presentation")
                exit(1)
            }
            #if !ISOLATED_TESTS
            // Wait for the WindowServer to finish displaying the non-activating panel.
            for _ in 0..<10 where !panel.occlusionState.contains(.visible) {
                await settle()
            }
            #endif
            @MainActor func requireTarget(_ phase: String, line: UInt = #line) {
                guard panel.isVisible, model.acceptsInput(panel), panel.attachedSheet == nil else {
                    print("Input interrupted at line", line, phase, "visible:", panel.isVisible, "key:", panel.isKeyWindow, "sheet:", panel.attachedSheet != nil)
                    board.releaseGlobally()
                    exit(1)
                }
            }
            @MainActor func waitForPanel(line: UInt = #line) async {
                for _ in 0..<80 {
                    if panel.attachedSheet == nil && panel.isVisible && model.acceptsInput(panel) {
                        // Don't dispatch into the same run-loop cycle that detached a sheet.
                        await Task.yield()
                        requireTarget("after sheet", line: line)
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(40))
                }
                requireTarget("sheet timeout", line: line)
            }
            @MainActor func cancelSheet(line: UInt = #line) async {
                guard let sheet = panel.attachedSheet, sheet.isVisible else {
                    fatalError("Missing sheet at line \(line)")
                }
                let escape = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: sheet.windowNumber,
                    context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                    isARepeat: false, keyCode: 53)!
                app.sendEvent(escape)
                await waitForPanel(line: line)
            }
            @MainActor func key(_ code: UInt16, _ chars: String, _ mods: NSEvent.ModifierFlags = [], line: UInt = #line) {
                // A nonactivating panel may lose focus while a UI test is running.
                // Never send synthetic keys to another window.
                requireTarget("key", line: line)
                app.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                    context: nil, characters: chars, charactersIgnoringModifiers: chars,
                    isARepeat: false, keyCode: code)!)
            }
            let button = model.status.button!
            @MainActor func checkPanel(_ phase: String) {
                #if ISOLATED_TESTS
                let visible = panel.isVisible && panel.screen != nil
                #else
                let visible = panel.isVisible && panel.occlusionState.contains(.visible)
                #endif
                print(phase, "visible:", visible, "key:", panel.isKeyWindow, "frame:", panel.frame)
                guard visible, model.acceptsInput(panel), model.demo, !model.recording else { exit(1) }
            }
            checkPanel("Launch")
            for code: UInt16 in [7, 8, 9] {
                precondition(model.blocksDemoShortcut(code, modifiers: .command))
                precondition(!model.blocksDemoShortcut(code, modifiers: []))
            }
            precondition(!model.blocksDemoShortcut(0, modifiers: .command))
            if CommandLine.arguments.contains("--library-only") {
                model.demo = false
                precondition(!model.blocksDemoShortcut(9, modifiers: .command))
                model.history = History()
                var rich = Clip.plain("first", from: "test")
                let html = Data("<b>first</b>".utf8)
                rich.html = html
                rich.pasteFormatsCapturedTogether = true
                model.insertClip(.plain("second", from: "test"))
                model.insertClip(rich)
                model.promptForGroup([rich.id])
                await settle()
                guard let sheet = panel.attachedSheet else { fatalError("New group sheet missing") }
                guard let field = sheet.firstResponder as? NSTextView else { fatalError("Group name not focused") }
                field.insertText("Travel", replacementRange: field.selectedRange())
                await settle()
                precondition(model.groupName == "Travel" && model.groups.isEmpty)
                let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: sheet.windowNumber,
                    context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
                    isARepeat: false, keyCode: 36)!
                app.sendEvent(enter)
                await waitForPanel()
                precondition(model.groups.first?.name == "Travel", "Return didn't create the group")
                precondition(panel.attachedSheet == nil, "Group sheet didn't close")
                model.tab = .group(model.groups.first!.id)
                precondition(model.visible.map(\.id) == [rich.id])
                model.choose(rich, copyOnly: true, plainOnly: true)
                precondition(!panel.isVisible && board.string(forType: .string) == "first" && board.data(forType: .html) == nil)
                model.show()
                await settle()
                model.prefs.plainByDefault = true
                model.choose(rich, copyOnly: true, plainOnly: false)
                precondition(!panel.isVisible && board.data(forType: .html) == html)
                model.show()
                await settle()
                model.beginSelection()
                model.markAll()
                await settle()
                key(8, "c", .command)
                precondition(board.string(forType: .string) == "first\nsecond" && !panel.isVisible)
                model.show()
                await settle()
                key(3, "f", .command)
                await settle()
                guard let search = panel.firstResponder as? NSTextView else { fatalError("Missing search field") }
                search.insertText("first", replacementRange: search.selectedRange())
                await settle()
                key(0, "a", .command)
                precondition(search.selectedRange().length == 5)
                key(51, "\u{7F}", .command)
                await settle()
                precondition(model.query.isEmpty && search.string.isEmpty && model.history.clips.count == 2 && model.deletion == nil)
                model.kind = .text
                model.sourceFilter = "test"
                model.query = "second"
                key(53, "\u{1b}")
                precondition(model.query.isEmpty && model.kind == .text && panel.isVisible)
                key(53, "\u{1b}")
                precondition(!model.hasFilters && panel.isVisible)
                model.detailTarget = rich
                await settle()
                precondition(panel.attachedSheet != nil && model.detailTarget?.id == rich.id)
                model.detailTarget = nil
                await waitForPanel()
                precondition(panel.attachedSheet == nil)
                model.keepOpen = true
                model.show() // Copy before the delayed launch retry fires.
                model.choose(rich, copyOnly: true)
                await settle()
                precondition(panel.isVisible && model.acceptsInput(panel))
                precondition(!model.settlingPanel && board.string(forType: .string) == "first")
                model.keepOpen = false
                model.show()
                await settle()
                print("Keep-open mode, app filter reset and content details sheet passed")
                model.beginSelection()
                model.markAll()
                key(2, "d", .command)
                precondition(model.history.clips.allSatisfy(\.star))
                key(53, "\u{1b}")
                await settle()
                key(51, "\u{7F}", .command)
                await settle()
                for _ in 0..<5 where panel.attachedSheet == nil { await settle() }
                precondition(model.deletion?.action == .single && panel.attachedSheet != nil && model.history.clips.count == 2)
                model.deletion = nil
                await waitForPanel()
                precondition(panel.attachedSheet == nil && model.history.clips.count == 2)
                model.select(1)
                key(8, "c", .command)
                precondition(!panel.isVisible && board.string(forType: .string) == "second" && model.feedback.message == "已复制")
                model.show()
                await settle()
                model.beginSelection()
                model.mark(model.visible[1])
                model.select(0)
                key(8, "c", .command)
                precondition(!panel.isVisible && board.string(forType: .string) == "second" && model.feedback.message == "已复制")
                print("Search select-all and clear, layered Escape, batch favorite, protected confirmation, copy-only shortcut passed")
                model.feedback.hideMessage()
                print("New group sheet, named membership, plain/rich copies and Cmd-C merge passed")
                model.show()
                await settle()
                precondition(panel.screen.map { panel.frame == Controller.panelFrame(in: $0.visibleFrame) } == true)
                let extra = Clip.plain("undo this", from: "test")
                model.insertClip(extra)
                model.select(0)
                key(51, "\u{7F}", .command)
                precondition(model.undoBatch?.clips.first?.id == extra.id)
                key(6, "z", .command)
                precondition(model.history.clips.first?.id == extra.id && model.undoBatch == nil)
                model.select(0)
                key(35, "p", .command)
                precondition(model.selected?.pinnedAt != nil)
                model.memoTarget = model.selected
                await settle()
                guard let memo = panel.attachedSheet, let input = memo.firstResponder as? NSTextView else {
                    fatalError("Memo sheet missing or not focused")
                }
                input.insertText("Weekend", replacementRange: input.selectedRange())
                await settle()
                app.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: memo.windowNumber,
                    context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
                    isARepeat: false, keyCode: 36)!)
                await waitForPanel()
                precondition(model.selected?.memo == "Weekend" && panel.attachedSheet == nil, "Memo not saved")
                model.datePickerOpen = true
                await settle()
                precondition(panel.attachedSheet != nil)
                model.datePickerOpen = false
                await waitForPanel()
                model.openSettings()
                await settle()
                guard let settings = model.settingsWindow, model.acceptsInput(settings) else { fatalError("Missing settings") }
                model.recordingKey = .panel
                app.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.control,.option],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: settings.windowNumber,
                    context: nil, characters: "b", charactersIgnoringModifiers: "b",
                    isARepeat: false, keyCode: 11)!)
                precondition(model.prefs.hotkey.0 == "⌃⌥B" && model.recordingKey == nil)
                settings.close()
                model.show()
                await settle()
                model.expiryTarget = model.selected
                await settle()
                precondition(panel.attachedSheet != nil)
                model.expiryTarget = nil
                await waitForPanel()
                print("Bottom panel placement, undo, pin, note sheet, calendar, expiry and settings shortcut recorder passed")
                board.releaseGlobally()
                app.terminate(nil)
                return
            }
            if CommandLine.arguments.contains("--daily-only") {
                model.demo = false
                model.history = History()
                let text = Clip.plain("Original", from: "Example")
                model.insertClip(text)
                model.insertClip(.plain("https://example.org/", from: "Test"))
                model.kind = .text
                await settle()
                let before = board.changeCount
                key(14, "e", .command)
                await settle()
                guard let field = panel.firstResponder as? NSTextView, field.string == text.content else {
                    fatalError("Editing did not focus the original text")
                }
                key(0, "a", .command)
                field.insertText("Edited\ncopy", replacementRange: field.selectedRange())
                await settle()
                precondition(model.draft == "Edited\ncopy" && model.history.clips.last?.content == "Original")
                key(53, "\u{1b}")
                await settle()
                precondition(model.discardPrompt && model.draft != nil)
                await cancelSheet()
                await settle()
                precondition(!model.discardPrompt && model.draft == "Edited\ncopy")
                precondition((panel.firstResponder as? NSTextView)?.string == model.draft,
                             "Continue editing must return focus to the draft")
                key(53, "\u{1b}")
                await settle()
                precondition(model.discardPrompt && panel.attachedSheet != nil)
                model.discardDraft()
                await waitForPanel()
                await settle()
                precondition(model.draft == nil && panel.isVisible && board.changeCount == before)
                key(14, "e", .command)
                await settle()
                model.draft = "Confirmed"
                key(36, "\r", .command)
                precondition(board.string(forType: .string) == "Confirmed" && !panel.isVisible)
                model.feedback.hideMessage()
                model.show()
                await settle()
                precondition(model.kind == nil)
                @MainActor func clickCard(_ number: Int, flags: NSEvent.ModifierFlags) async {
                    // Like key(), target the nonactivating test panel even after the editor closed.
                    requireTarget("before click")
                    let point = NSPoint(x: 100 + number * 234, y: 125)
                    panel.contentView?.layoutSubtreeIfNeeded()
                    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                        let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: flags,
                            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                            context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
                        #if ISOLATED_TESTS
                        panel.sendEvent(event)
                        #else
                        app.postEvent(event, atStart: false)
                        #endif
                    }
                    // SwiftUI waits for the system double-click interval before committing a plain tap.
                    try? await Task.sleep(for: .seconds(max(0.65, NSEvent.doubleClickInterval + 0.35)))
                    requireTarget("after click")
                    print("Clicked", number, flags.rawValue, "index", model.index, "selected", model.markedIDs.count)
                }
                await clickCard(0, flags: .command)
                precondition(model.selecting && model.markedIDs.count == 1, "Cmd-click failed")
                await clickCard(1, flags: .shift)
                precondition(model.markedIDs.count == 2, "Shift-click failed")
                await clickCard(1, flags: [])
                precondition(model.markedIDs == [model.visible[0].id],
                             "Multi-select toggle failed, count \(model.markedIDs.count), key \(panel.isKeyWindow), interval \(NSEvent.doubleClickInterval)")
                print("Cmd-click, shift-click and ordinary multi-select click passed")
                await settle()
                key(0, "a", .command)
                precondition(model.markedIDs.count == 2)
                key(51, "\u{7f}", .command)
                await settle()
                precondition(model.deletion?.count == 2 && model.history.clips.count == 2)
                for _ in 0..<5 where panel.attachedSheet == nil { await settle() }
                precondition(panel.attachedSheet != nil, "Missing confirmation sheet")
                await cancelSheet()
                precondition(model.deletion == nil && panel.attachedSheet == nil && model.history.clips.count == 2)
                precondition(model.selecting && model.markedIDs.count == 2)
                #if ISOLATED_TESTS
                // Exercise the deferred resignation callback with a live selection.
                // A re-open supersedes it. An ordinary switch away clears selection.
                let loss = Notification(name: NSWindow.didResignKeyNotification, object: panel)
                model.windowDidResignKey(loss)
                model.show()
                await settle()
                requireTarget("stale resignation")
                precondition(model.selecting && model.markedIDs.count == 2)
                model.windowDidResignKey(loss)
                await settle()
                precondition(!panel.isVisible && !model.selecting && model.markedIDs.isEmpty)
                precondition(model.history.clips.count == 2)
                model.show()
                await settle()
                requireTarget("reopened after focus loss")
                print("Stale resignation preserved both selections, ordinary focus loss dismissed and reset selection")
                #endif
                model.endSelection()
                model.linkRequest = model.history.clips.first(where: { $0.kind == .link })
                for _ in 0..<5 where panel.attachedSheet == nil { await settle() }
                precondition(panel.attachedSheet != nil && model.fetchingLinks.isEmpty, "Missing link consent sheet")
                model.linkRequest = nil
                await waitForPanel()
                precondition(panel.attachedSheet == nil && model.fetchingLinks.isEmpty)
                print("Link consent and cancellation without a network request passed")
                print("Editor focus, selection, cancellation, copy shortcut and batch confirmation passed")
                board.releaseGlobally()
                app.terminate(nil)
                return
            }
            model.beginRegionCapture { fatalError("Demo must never capture") }
            precondition(!model.screenshot.active)
            if CommandLine.arguments.contains("--capture-only") {
                model.demo = false
                await testCapture(model, board: board, photo: Clip(kind: .picture, content: "1080 × 200", image: testImage()))
                board.releaseGlobally()
                app.terminate(nil)
                return
            }
            let original = panel.frame
            key(49, " ")
            await settle()
            precondition(model.previewing && panel.frame.height > original.height,
                         "Preview state \(model.previewing), key \(panel.isKeyWindow), frame \(panel.frame)")
            key(124, "\u{F703}")
            await settle()
            precondition(model.selected?.kind == .text)
            key(53, "\u{1B}")
            await settle()
            precondition(!model.previewing && panel.isVisible && panel.frame == original && model.index == 1)
            let before = board.changeCount
            key(21, "4", .command)
            precondition(model.selected?.kind == .color && board.changeCount == before && panel.isVisible)
            key(3, "f", .command)
            await settle()
            // Commit a search term directly so this test also works with an active IME.
            guard let editor = panel.firstResponder as? NSTextView else {
                fatalError("Search field not focused after preview, key window: \(panel.isKeyWindow)")
            }
            editor.insertText("s", replacementRange: editor.selectedRange())
            await settle()
            precondition(model.query == "s")
            precondition(panel.firstResponder === editor && !editor.hasMarkedText())
            print("Search cursor", editor.selectedRange(), "key window", panel.isKeyWindow)
            key(49, " ")
            await settle()
            print("Committed search", editor.string.debugDescription, model.query.debugDescription)
            precondition(model.query == "s " && !model.previewing, "Search lost whitespace: \(model.query)")
            key(125, "\u{F701}")
            precondition(model.navigating && model.selected != nil,
                         "Down key: key=\(panel.isKeyWindow), navigating=\(model.navigating), results=\(model.visible.count), marked=\(editor.hasMarkedText())")
            key(49, " ")
            precondition(model.previewing, "Space key: key=\(panel.isKeyWindow), query=\(model.query), marked=\(editor.hasMarkedText())")
            await settle()
            precondition(model.previewing, "Preview closed while waiting, key=\(panel.isKeyWindow)")
            key(49, " ")
            await settle()
            precondition(!model.previewing && model.query == "s ")
            print("Space, arrows, Escape, demo isolation and multi-keyword search passed")
            for i in 1...3 {
                model.dismiss()
                await settle()
                precondition(!panel.isVisible)
                precondition(button.sendAction(button.action!, to: button.target))
                await settle()
                checkPanel("Status action \(i)")
                precondition(panel.frame.minY == panel.screen!.visibleFrame.minY + 16)
            }
            model.dismiss()
            await settle()
            _ = model.applicationShouldHandleReopen(app, hasVisibleWindows: false)
            await settle()
            checkPanel("Reopen")
            precondition(panel.frame.minY == panel.screen!.visibleFrame.minY + 16)
            model.toggle()
            await settle()
            precondition(!panel.isVisible)
            model.toggle()
            await settle()
            checkPanel("Shortcut callback")
            let beforeSetup = board.changeCount
            model.record()
            for _ in 0..<10 where panel.attachedSheet == nil { await settle() }
            precondition(panel.attachedSheet != nil && model.demo && !model.recording)
            model.firstRecordingPrompt = false
            await waitForPanel()
            precondition(model.demo && !model.recording && board.changeCount == beforeSetup)
            print("First-use sheet and cancellation without recording passed")
            await testReliability(model, board: board)
            try! await testSaveFailure()
            let afterReliability = board.changeCount
            model.demo = false
            model.history = History()
            for i in (1...10).reversed() {
                model.history.insert(.plain("item \(i)", from: i.isMultiple(of: 2) ? "Even" : "Odd"))
            }
            model.query = "Even"
            await settle()
            precondition(model.visible.map(\.content) == ["item 2", "item 4", "item 6", "item 8", "item 10"],
                         "Unexpected filtered results, count \(model.visible.count), focused \(panel.isKeyWindow)")
            key(25, "9", .command)
            precondition(panel.isVisible && board.changeCount == afterReliability)
            model.destination = nil
            key(19, "2", .command)
            precondition(panel.isVisible && model.selected?.content == "item 4" && board.changeCount == afterReliability)
            model.choose(model.selected!, copyOnly: true)
            precondition(!panel.isVisible && board.string(forType: .string) == "item 4")
            model.show()
            await settle()
            model.destination = nil
            key(25, "9", .command)
            precondition(model.selected?.content == "item 9")
            model.favorite(model.visible[6])
            model.tab = .favorites
            key(18, "1", .command)
            precondition(model.selected?.content == "item 7")
            print("Filtered shortcuts, ninth result, favorites and out-of-bounds passed")
            model.dismiss()
            model.show()
            await settle()
            let url = URL(fileURLWithPath: "Resources/Fuji.png").standardizedFileURL
            model.history.insert(Clip(kind: .files, content: "Fuji.png", files: [url]))
            model.select(0)
            key(49, " ")
            await settle()
            precondition(model.previewing && model.selected?.kind == .files)
            key(49, " ")
            await settle()
            precondition(!model.previewing)
            model.dismiss()
            let photo = Clip(kind: .picture, content: "1080 × 200", image: testImage())
            precondition(Clipboard.write(photo, to: board))
            model.recording = true
            model.poll()
            let imageID = model.selected!.id
            model.query = "东京 MEMORA 图片"
            for _ in 0..<600 where model.recognizing { await settle() }
            guard let result = model.selected, result.id == imageID, let text = result.recognizedText else {
                fatalError("Vision recognition or search failed: \(model.history.clips.first!.recognition)")
            }
            let tokyo = result.recognition.highlightBoxes(for: "东京")
            let memora = result.recognition.highlightBoxes(for: "memora")
            precondition(tokyo.count == 1 && memora.count == 1 && tokyo[0].maxX < memora[0].minX)
            precondition(result.recognition.highlightBoxes(for: "东京 MEMORA 图片") == tokyo + memora)
            precondition(result.recognition.highlightBoxes(for: "图片").isEmpty)
            precondition(result.recognition.highlightBoxes(for: "").isEmpty)
            print("OCR result matched both keywords and located them separately in the image")
            model.show()
            await settle()
            model.query = "东京"
            await settle()
            key(16, "y", .command)
            await settle()
            precondition(model.previewing, "Preview key window: \(panel.isKeyWindow), query: \(model.query)")
            key(36, "\r", .command)
            model.poll()
            precondition(!panel.isVisible && board.string(forType: .string) == text)
            precondition(model.history.clips.first?.identity == photo.identity)
            model.show()
            await settle()
            precondition(model.visible.first?.identity == photo.identity)
            model.choose(model.selected!, copyOnly: true)
            precondition(board.data(forType: .png) == photo.image,
                         "Original image shortcut: key=\(panel.isKeyWindow), visible=\(panel.isVisible), results=\(model.visible.count)")
            model.clearHistory()
            model.history.insert(photo)
            model.recognizeNextImage()
            model.clearHistory()
            for _ in 0..<600 where model.recognizing { await settle() }
            precondition(!model.recognizing && model.history.clips.isEmpty)
            model.recording = false
            print("File preview, Vision, OCR search, text copy, original image and stale result passed")
            await testCapture(model, board: board, photo: photo)
            model.openSettings()
            await settle()
            precondition(!panel.isVisible && model.settingsWindow?.isVisible == true)
            precondition(model.prefs.storage == .all)
            model.showAbout()
            await settle()
            precondition(model.settingsPage == 3 && model.settingsWindow?.isVisible == true)
            precondition(!model.updates.automatic && !model.updates.checking)
            model.settingsWindow?.close()
            print("Settings window and privacy defaults passed")
            board.releaseGlobally()
            app.terminate(nil)
        }
        withExtendedLifetime(model) { app.run() }
    }
}
