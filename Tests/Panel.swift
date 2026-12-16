import AppKit

// Exercise the real event loop without registering a hotkey or using the system clipboard.
@main struct PanelTest {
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

    @MainActor static func main() {
        setbuf(stdout, nil)
        let app = NSApplication.shared
        let model = Controller()
        let board = NSPasteboard.withUniqueName()
        model.pasteboard = board
        app.setActivationPolicy(.accessory)
        app.delegate = model
        Task { @MainActor in
            func settle() async {
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
            await settle()
            let panel = model.panel!
            @MainActor func key(_ code: UInt16, _ chars: String, _ mods: NSEvent.ModifierFlags = []) {
                app.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                    context: nil, characters: chars, charactersIgnoringModifiers: chars,
                    isARepeat: false, keyCode: code)!)
            }
            let button = model.status.button!
            @MainActor func checkPanel(_ phase: String) {
                let visible = panel.isVisible && panel.occlusionState.contains(.visible)
                print(phase, "visible:", visible, "key:", panel.isKeyWindow, "frame:", panel.frame)
                guard visible, panel.isKeyWindow, model.demo, !model.recording else { exit(1) }
            }
            checkPanel("Launch")
            let original = panel.frame
            key(49, " ")
            await settle()
            precondition(model.previewing && panel.frame.height > original.height)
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
            key(49, " ")
            await settle()
            precondition(model.query == "s " && !model.previewing, "Search lost whitespace: \(model.query)")
            key(125, "\u{F701}")
            key(49, " ")
            await settle()
            precondition(model.previewing)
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
                precondition(panel.frame.maxY == panel.screen!.visibleFrame.maxY - 8)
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
            model.demo = false
            model.history = History()
            for i in (1...10).reversed() {
                model.history.insert(.plain("item \(i)", from: i.isMultiple(of: 2) ? "Even" : "Odd"))
            }
            model.query = "Even"
            key(25, "9", .command)
            precondition(panel.isVisible && board.changeCount == before)
            key(19, "2", .command)
            precondition(!panel.isVisible && board.string(forType: .string) == "item 4")
            model.show()
            await settle()
            key(25, "9", .command)
            precondition(board.string(forType: .string) == "item 9")
            model.show()
            await settle()
            model.favorite(model.visible[6])
            model.tab = .favorites
            key(18, "1", .command)
            precondition(board.string(forType: .string) == "item 7")
            print("Filtered shortcuts, ninth result, favorites and out-of-bounds passed")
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
            precondition(photo.write(board))
            model.recording = true
            model.poll()
            let imageID = model.selected!.id
            model.query = "东京 MEMORA 图片"
            for _ in 0..<200 where model.recognizing { await settle() }
            guard let result = model.selected, result.id == imageID, let text = result.recognizedText else {
                fatalError("Vision recognition or search failed: \(model.history.clips.first!.recognition)")
            }
            print("OCR result matched both keywords")
            model.show()
            await settle()
            model.query = "东京"
            await settle()
            key(16, "y", .command)
            await settle()
            precondition(model.previewing, "Preview key window: \(panel.isKeyWindow), query: \(model.query)")
            model.copyRecognizedText(result)
            model.poll()
            precondition(!panel.isVisible && board.string(forType: .string) == text)
            precondition(model.history.clips.first?.identity == photo.identity)
            model.show()
            await settle()
            key(18, "1", .command)
            precondition(board.data(forType: .png) == photo.image)
            model.clearHistory()
            model.history.insert(photo)
            model.recognizeNextImage()
            model.clearHistory()
            for _ in 0..<200 where model.recognizing { await settle() }
            precondition(!model.recognizing && model.history.clips.isEmpty)
            model.recording = false
            print("File preview, Vision, OCR search, text copy, original image and stale result passed")
            model.openSettings()
            await settle()
            precondition(!panel.isVisible && model.settingsWindow?.isVisible == true)
            precondition(!model.prefs.persist && !model.prefs.resume && !model.prefs.paste)
            model.settingsWindow?.close()
            print("Settings window and privacy defaults passed")
            board.releaseGlobally()
            app.terminate(nil)
        }
        withExtendedLifetime(model) { app.run() }
    }
}
