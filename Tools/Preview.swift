import SwiftUI
import CryptoKit

@main struct Preview {
    @MainActor static func testRestore() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        let store = Archive(url: folder.appendingPathComponent("mock.enc")) { _ in key }
        let live = Controller(archive: store)
        live.restore(Preferences(started: true))
        let sample = Clip.plain("RESTART_TEST", from: "test")
        live.history.insert(sample)
        live.favorite(sample)
        live.toggleWork(sample)
        precondition(live.writer.flush())
        let saved = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(live.prefs))
        let next = Controller(archive: store)
        next.restore(saved)
        precondition(!next.demo && !next.recording && next.visible.count == 1)
        precondition(next.selected?.star == true && next.selected?.work == true && next.selected?.id == sample.id)
        let original = try Data(contentsOf: store.url)
        var available = false
        let locked = Controller(archive: Archive(url: store.url) { _ in
            guard available else { throw VaultError.unavailable }
            return key
        })
        locked.restore(saved)
        locked.record()
        precondition(locked.timer == nil && !locked.canRecordScreenshot(from: "test"))
        precondition(!locked.insertClip(.plain("temporary", from: "test")))
        precondition(!locked.recording && locked.history.clips.isEmpty && locked.retentionHint.contains("暂停"))
        locked.persistHistory()
        precondition(locked.locked && locked.writer.flush())
        let unchanged = try Data(contentsOf: store.url)
        precondition(unchanged == original)
        available = true
        locked.loadArchive()
        precondition(!locked.locked && locked.storageMessage.isEmpty && !locked.recording)
        precondition(locked.selected?.id == sample.id)
        print("Saved history survives a restart and a denied archive unlock")
    }

    @MainActor static func main() throws {
        let _ = NSApplication.shared
        try testRestore()
        let setup = NSHostingView(rootView: FirstRecordingSheet(model: Controller()).background(Color(nsColor: .windowBackgroundColor)))
        setup.frame = NSRect(origin: .zero, size: setup.fittingSize)
        let sheet = NSWindow(contentRect: setup.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        sheet.contentView = setup
        setup.layoutSubtreeIfNeeded()
        sheet.displayIfNeeded()
        let bitmap = setup.bitmapImageRepForCachingDisplay(in: setup.bounds)!
        setup.cacheDisplay(in: setup.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/RecordingSetup.png"))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        let model = Controller(archive: Archive(url: folder.appendingPathComponent("preview.enc")) { _ in key })
        defer { precondition(model.writer.flush()) }
        model.pasteboard = .withUniqueName()
        defer { model.pasteboard.releaseGlobally() }
        precondition(model.demo && !model.recording && model.timer == nil)
        precondition(Set(model.visible.map(\.kind)) == Set(Kind.allCases))
        precondition(model.visible[0].image != nil)
        model.choose(model.visible[0])
        precondition(!model.note.isEmpty)
        model.query = "Safari 链接"
        precondition(model.visible.count == 1)
        model.query = ""
        model.tab = .favorites
        precondition(model.visible.count == 1)
        model.tab = .work
        precondition(model.visible.count == 1)
        model.tab = .history
        precondition(model.visible[2].linkPreview != nil)
        model.reportPanelKey(true)
        for (width, dark, suffix) in [(1190.0, false, ""), (1190, true, "-dark"), (640, false, "-compact"),
                                      (420, false, "-mini"), (620, true, "-key-conflict"), (1190, false, "-offline"), (960, false, "-multi"),
                                      (420, false, "-multimini"), (420, false, "-filter"), (640, true, "-editor"),
                                      (960, false, "-groups"), (960, false, "-organized"), (640, true, "-search"),
                                      (620, false, "-warnings")] {
            if suffix == "-warnings" {
                model.resetFilters()
                model.query = ""
                model.delete(model.visible.first { !$0.protected }!)
                model.skipNext = true
                model.storageMessage = "加密保存失败，部分更改未写入。请检查钥匙串和磁盘。"
                model.accessDenied = true
                model.capacityWarning = "空间不足，上一条未收录。请检查容量上限、收藏和分组。"
            }
            if suffix == "-search" {
                model.tab = .history
                model.sourceFilter = "示例"
                model.kind = .text
                model.query = "普通 预览"
            }
            if suffix == "-key-conflict" { model.reportPanelKey(false) }
            if suffix == "-offline" {
                model.reportPanelKey(true)
                model.demo = false
                model.recording = true
                model.shortcut = true
                model.captureKeyAvailable = true
                model.history = History()
                model.history.insert(.plain("https://example.org/notes", from: "浏览器"))
                model.history.insert(.plain("#FFFFEE", from: "示例"))
                model.history.insert(.plain("这是一段较长的普通文本，用于检查用户复制的内容是否可以在预览中自然换行并且保持可读性。", from: "示例"))
                model.history.insert(Clip(kind: .files, content: "多文件示例.txt", files: [URL(fileURLWithPath: "/项目笔记.txt"), URL(fileURLWithPath: "/清单.txt")]))
            }
            if suffix == "-multi" {
                model.createGroup("设计参考", members: [model.visible[1].id, model.visible[2].id])
                model.createGroup("周报")
                model.beginSelection()
                model.mark(model.visible[0])
                model.mark(model.visible[2])
                model.note = ""
            } else if suffix == "-multimini" {
                model.select(0)
            } else if suffix == "-filter" {
                model.kind = .text
                model.query = "普通"
            } else if suffix == "-editor" {
                model.startEditing(model.visible[0])
            } else if suffix == "-groups" {
                model.draft = nil
                model.kind = nil
                model.query = ""
                model.tab = .group(model.groups[0].id)
            }
            if suffix == "-organized" {
                model.tab = .history
                let card = model.visible[1]
                model.togglePin(card)
                model.saveMemo(card.id, input: "周报 · 待完善的段落")
                model.dateFilter = .today
                model.note = ""
            }
            let root = Shelf(model: model)
                .frame(width: width, height: Controller.shelfHeight).padding(10)
                .background(Color(white: dark ? 0.12 : 0.91))
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .environment(\.colorScheme, dark ? .dark : .light)
            let host = NSHostingView(rootView: root)
            host.frame = NSRect(x: 0, y: 0, width: width+20, height: Controller.shelfHeight+20)
            let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let path = "build/Memora" + suffix + ".png"
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
        }
        model.draft = nil
        model.skipNext = false
        model.storageMessage = ""
        model.accessDenied = false
        model.capacityWarning = ""
        model.discardUndo()
        for page in 0...4 {
            model.settingsPage = page
            let host = NSHostingView(rootView: SettingsView(model: model))
            host.frame = NSRect(x: 0, y: 0, width: 620, height: 470)
            let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: page == 2 ? .darkAqua : .aqua)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/settings-\(page).png"))
        }
        for filled in [false, true] {
            let icon = Brand.statusImage(side: 19, filled: filled)
            let path = filled ? "build/recording.png" : "build/paused.png"
            let rep = NSBitmapImageRep(data: icon.tiffRepresentation!)!
            try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
        }
        print("Demo and preview passed")
    }
}
