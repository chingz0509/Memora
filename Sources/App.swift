import SwiftUI
import Carbon.HIToolbox

final class Tray: NSPanel {
    override var canBecomeKey: Bool {true}
}
private let pressed: EventHandlerUPP = { _, event, _ in
    guard let event else {return OSStatus(eventNotHandledErr)}
    var id = EventHotKeyID()
    GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
    guard id.signature == 0x4D454D4F else {return OSStatus(eventNotHandledErr)}
    DispatchQueue.main.async { (NSApp.delegate as? Controller)?.toggle() }
    return noErr
}

@MainActor final class Controller: NSObject, ObservableObject, NSApplicationDelegate, NSWindowDelegate {
    @Published var history = History()
    @Published var query = "" { didSet { index = 0; note = "" } }
    @Published var tab: ShelfTab = .history { didSet { index = 0; note = "" } }
    @Published var index = 0
    @Published var demo = true
    @Published var clear = false
    @Published var recording = false
    @Published var focus = 0
    @Published var note = ""
    @Published var shortcut = false
    var visible: [Clip] { history.search(query, tab: tab) }
    var selected: Clip? {visible.indices.contains(index) ? visible[index] : nil}
    var status: NSStatusItem!
    var panel: Tray!
    var lastChange = 0
    var timer: Timer?
    var hotKey: EventHotKeyRef?
    var monitor: Any?
    var settingsWindow: NSWindow?
    var destination: NSRunningApplication?
    var expiry: Timer?
    var installedHandler = false
    let archive: Archive
    lazy var writer = ArchiveWriter(archive)
    @Published var locked = false
    @Published var storageMessage = ""
    @Published var prefs = Preferences() {
        didSet {
            #if !PREVIEW
            prefs.save()
            #endif
        }
    }

    override convenience init() { self.init(archive: .local) }

    init(archive: Archive) {
        self.archive = archive
        super.init()
        history = Samples.history()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.target = self
        status.button?.action = #selector(showFromMenuBar(_:))
        status.button?.sendAction(on: [.leftMouseUp,.rightMouseUp])
        refreshStatus()
        panel = Tray(contentRect: NSRect(x:0,y:0,width:960,height:324), styleMask:[.borderless,.nonactivatingPanel,.fullSizeContentView], backing:.buffered, defer:false)
        panel.title = "Memora"
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        let backdrop = NSVisualEffectView(frame: panel.contentRect(forFrameRect: panel.frame))
        backdrop.material = .underWindowBackground
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        backdrop.wantsLayer = true
        backdrop.layer?.cornerRadius = 19
        backdrop.layer?.cornerCurve = .continuous
        backdrop.layer?.masksToBounds = true
        let host = NSHostingView(rootView: Shelf(model: self))
        host.frame = backdrop.bounds
        host.autoresizingMask = [.width, .height]
        backdrop.addSubview(host)
        panel.contentView = backdrop
        monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
                guard let self, self.panel.isKeyWindow, self.panel.attachedSheet == nil,
                     (self.panel.firstResponder as? NSTextView)?.hasMarkedText() != true else {return event}
                let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                if mods.contains(.command) {
                    switch event.keyCode {
                    case 43: self.openSettings()
                    case 3: self.focus += 1
                    case 2:
                        if let item = self.selected {
                            if mods.contains(.shift) { self.toggleWork(item) }
                            else { self.favorite(item) }
                        }
                    case 51: if let item = self.selected {self.delete(item)}
                    case 13: self.dismiss()
                    case 12: NSApp.terminate(nil)
                    default: return event
                    }
                    return nil
                }
                switch event.keyCode {
                case 53: self.dismiss()
                case 36,76: if let item = self.selected { self.choose(item) }
                case 123,124,125,126:
                    if !self.query.isEmpty && (event.keyCode == 123 || event.keyCode == 124) {return event}
                    let delta = (event.keyCode == 123 || event.keyCode == 126) ? -1 : 1
                    self.index = max(0,min(self.visible.count - 1,self.index+delta))
                default: return event
                }
                return nil
        }
        loadState()
        expiry = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pruneHistory() }
        }
        show()
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !demo, prefs.persist, !writer.flush() else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "部分记录未能保存"
        alert.informativeText = "退出可能丢失更改。请检查钥匙串和磁盘空间。"
        alert.addButton(withTitle: "取消")
        alert.addButton(withTitle: "仍然退出")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
    func refreshStatus() {
        status.button?.image = Brand.statusImage(side: 19, filled: recording)
        status.button?.toolTip = recording ? "打开 Memora · 正在记录" : "打开 Memora · 未记录"
        status.button?.setAccessibilityLabel("打开 Memora")
    }
    func installKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        if let old = hotKey { UnregisterEventHotKey(old); hotKey = nil }
        if !installedHandler {
            guard InstallEventHandler(GetApplicationEventTarget(),pressed,1,&spec,nil,nil) == noErr else { return }
            installedHandler = true
        }
        shortcut = RegisterEventHotKey(UInt32(prefs.hotkey.1), UInt32(prefs.hotkey.2), EventHotKeyID(signature:0x4D454D4F,id:1), GetApplicationEventTarget(), 0, &hotKey) == noErr
    }
    func record() {
        let firstRun = demo
        if demo {
            demo = false
            prefs.started = true
            history = History(limit: prefs.limit)
            query = ""
            tab = .history
            installKey()
        }
        timer?.invalidate()
        recording.toggle()
        note = ""
        refreshStatus()
        if firstRun && !prefs.persist { note = "退出即清空。需要跨天找回？到设置 → 历史记录开启本机加密保存。" }
        if !recording && prefs.resume { prefs.resume = false }
        if recording {
            lastChange = NSPasteboard.general.changeCount
            let t = Timer(timeInterval:0.48,repeats:true) { [weak self] _ in
                MainActor.assumeIsolated { self?.poll() }
            }
            t.tolerance = 0.06
            RunLoop.main.add(t,forMode:.common)
            timer = t
        }
    }
    func poll() {
        guard recording else {return}
        let pb = NSPasteboard.general
        let count = pb.changeCount
        guard count != lastChange else {return}
        lastChange = count
        let app = NSWorkspace.shared.frontmostApplication
        if let id = app?.bundleIdentifier, prefs.excluded[id] != nil { return }
        guard var clip = Clip.read(pb, app:app?.bundleIdentifier ?? "", name:app?.localizedName ?? "其他应用"), pb.changeCount == count else {return}
        clip.sourceIcon = app?.icon
        history.insert(clip)
        index = 0
        note = history.clips.first?.id == clip.id ? "" : "空间已满，请移除部分收藏或工作卡片"
        persistHistory()
    }
    func windowDidResignKey(_ n: Notification) {
        // Finish the current focus change before hiding. Menu tracking can
        // temporarily take focus and the panel may already be key again.
        DispatchQueue.main.async { [weak self] in
            guard let panel = self?.panel, panel.isVisible, !panel.isKeyWindow,
                  panel.attachedSheet == nil else { return }
            panel.orderOut(nil)
        }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return false
    }

    @objc private func showFromMenuBar(_ sender: NSStatusBarButton) {
        let point = NSEvent.mouseLocation
        // A menu bar click should always reveal the panel, even if AppKit
        // briefly returns key status to the old window on mouse-up.
        DispatchQueue.main.async { [weak self] in self?.show(under: point) }
    }

    func toggle() {
        if panel.isVisible && panel.isKeyWindow { dismiss() } else { show() }
    }

    static func panelFrame(in rect: NSRect, under point: NSPoint?) -> NSRect {
        let width = min(1190, rect.width - 32)
        let x = min(max((point?.x ?? rect.midX) - width/2, rect.minX + 16), rect.maxX - width - 16)
        let y = point == nil ? rect.minY + 16 : rect.maxY - 324 - 8
        return NSRect(x: x, y: y, width: width, height: 324)
    }

    func show(under point: NSPoint? = nil) {
        guard panel.attachedSheet == nil else { return }
        destination = targetApp
        pruneHistory()
        let pointer = point ?? NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else { return }
        panel.setFrame(Self.panelFrame(in: screen.visibleFrame, under: point), display: true)
        if !panel.isVisible {
            query = ""
            tab = .history
            note = ""
        }
        // A nonactivating panel can take keyboard focus without switching away
        // from the target app or waiting for an application activation request.
        panel.orderFrontRegardless()
        panel.makeKeyAndOrderFront(nil)
        focus += 1
    }
    func dismiss() {
        panel.orderOut(nil)
    }
    func choose(_ clip: Clip, copyOnly: Bool = false) {
        if demo { note = "示例不会写入剪贴板。点「开启记录」开始使用。"; return }
        guard clip.write(.general) else {note = "复制失败，请检查原文件是否还在"; return}
        lastChange = NSPasteboard.general.changeCount
        dismiss()
        if !copyOnly && prefs.paste { pasteIfSafe(to: destination, change: lastChange) }
    }
    func delete(_ item:Clip) {
        history.remove(item.id)
        pruneHistory()
        persistHistory()
        index = max(0,min(index,visible.count-1))
    }
    func toggleWork(_ item: Clip) {
        history.toggleWork(item.id)
        pruneHistory()
        persistHistory()
        index = min(index, max(0, visible.count - 1))
    }
    func favorite(_ item:Clip) {
        history.toggle(item.id)
        pruneHistory()
        persistHistory()
        index = max(0,min(index,visible.count-1))
    }
}
#if !PREVIEW
@main struct MemoraApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let controller = Controller()
        app.setActivationPolicy(.accessory)
        app.delegate = controller
        withExtendedLifetime(controller) { app.run() }
    }
}
#endif
