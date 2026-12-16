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
    let action = id.id
    DispatchQueue.main.async {
        guard let controller = NSApp.delegate as? Controller else { return }
        switch action {
        case 1: controller.toggle()
        case 2: controller.captureRegion()
        default: break
        }
    }
    return noErr
}

@MainActor final class Controller: NSObject, ObservableObject, NSApplicationDelegate, NSWindowDelegate {
    @Published var history = History()
    @Published var query = "" {
        didSet {
            // Reattaching the field after preview may write back the same string.
            guard query != oldValue else { return }
            index = 0
            note = ""
            navigating = false
        }
    }
    @Published var tab: ShelfTab = .history { didSet { index = 0; note = ""; navigating = true } }
    @Published var index = 0
    @Published private(set) var previewing = false
    private var shelfFrame = NSRect.zero
    var navigating = false
    @Published var recognizing = false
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
    lazy var pasteboard = NSPasteboard.general
    var lastChange = 0
    var timer: Timer?
    var hotKey: EventHotKeyRef?
    var captureHotKey: EventHotKeyRef?
    @Published var captureKeyAvailable = false
    @Published var needsCapturePermission = false
    let screenshot = RegionCapture()
    var systemShots: SystemShotMonitor?
    @Published var screenshotFolder: URL?
    @Published var screenshotWarning = ""
    var nextFolderCheck = Date.distantPast
    var monitor: Any?
    var settingsWindow: NSWindow?
    @Published var settingsPage = 0
    let updates = UpdateChecker()
    private var updateTimer: Timer?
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
        host.sizingOptions = []
        host.frame = backdrop.bounds
        host.autoresizingMask = [.width, .height]
        backdrop.addSubview(host)
        panel.contentView = backdrop
        monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
                guard let self, self.panel.isKeyWindow, self.panel.attachedSheet == nil,
                     (self.panel.firstResponder as? NSTextView)?.hasMarkedText() != true else {return event}
                let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                if mods.contains(.command) {
                    if mods.intersection([.command,.shift,.option,.control]) == .command,
                       let i = Self.shortcutIndex(event.keyCode) {
                        if !event.isARepeat { self.chooseNumber(i) }
                        return nil
                    }
                    switch event.keyCode {
                    case 43: self.openSettings()
                    case 3:
                        self.closePreview()
                        self.navigating = false
                        self.focus += 1
                    case UInt16(kVK_ANSI_Y): if !event.isARepeat { self.togglePreview() }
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
                case 53: self.previewing ? self.closePreview() : self.dismiss()
                case UInt16(kVK_Space):
                    guard mods.intersection([.shift,.option,.control]).isEmpty,
                          self.previewing || self.query.isEmpty || self.navigating else { return event }
                    if !event.isARepeat { self.togglePreview() }
                case 36,76: if let item = self.selected { self.choose(item) }
                case 123,124,125,126:
                    if !self.previewing && !self.query.isEmpty && (event.keyCode == 123 || event.keyCode == 124) {
                        self.navigating = false
                        return event
                    }
                    let delta = (event.keyCode == 123 || event.keyCode == 126) ? -1 : 1
                    self.select(self.index + delta)
                default: return event
                }
                return nil
        }
        loadState()
        #if !PREVIEW
        updates.checkIfDue()
        updateTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updates.checkIfDue() }
        }
        #endif
        expiry = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pruneHistory() }
        }
        show()
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        screenshot.cancel()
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
        installCaptureKey()
    }
    func installCaptureKey() {
        if let old = captureHotKey { UnregisterEventHotKey(old); captureHotKey = nil }
        captureKeyAvailable = false
        let key = prefs.captureKey
        guard !demo, installedHandler, key.2 != 0 else { return }
        captureKeyAvailable = RegisterEventHotKey(UInt32(key.1), UInt32(key.2),
            EventHotKeyID(signature: 0x4D454D4F, id: 2), GetApplicationEventTarget(), 0, &captureHotKey) == noErr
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
        refreshSystemShots()
        if recording {
            lastChange = pasteboard.changeCount
            let t = Timer(timeInterval:0.48,repeats:true) { [weak self] _ in
                MainActor.assumeIsolated { self?.poll() }
            }
            t.tolerance = 0.06
            RunLoop.main.add(t,forMode:.common)
            timer = t
        }
    }
    func poll() {
        guard recording, !screenshot.active else {return}
        if prefs.collectScreenshots == true && prefs.screenshotDirectory == nil && Date() >= nextFolderCheck {
            refreshSystemShots()
        }
        let pb = pasteboard
        let count = pb.changeCount
        guard count != lastChange else {return}
        lastChange = count
        let app = NSWorkspace.shared.frontmostApplication
        if let id = app?.bundleIdentifier, prefs.excluded[id] != nil { return }
        guard var clip = Clip.read(pb, app:app?.bundleIdentifier ?? "", name:app?.localizedName ?? "其他应用"), pb.changeCount == count else {return}
        clip.sourceIcon = app?.icon
        insertClip(clip)
    }
    func insertClip(_ clip: Clip) {
        let previewID = previewing ? selected?.id : nil
        history.insert(clip)
        index = previewID.flatMap { id in visible.firstIndex { $0.id == id } } ?? 0
        if previewing && selected?.id != previewID { closePreview() }
        note = history.clips.first?.id == clip.id ? "" : "空间已满，请移除部分收藏或工作卡片"
        persistHistory()
        recognizeNextImage()
    }
    func windowDidResignKey(_ n: Notification) {
        // Finish the current focus change before hiding. Menu tracking can
        // temporarily take focus and the panel may already be key again.
        DispatchQueue.main.async { [weak self] in
            guard let panel = self?.panel, panel.isVisible, !panel.isKeyWindow,
                  panel.attachedSheet == nil else { return }
            self?.dismiss()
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
        guard panel.attachedSheet == nil, !screenshot.active else { return }
        closePreview()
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
        closePreview()
    }
    static func shortcutIndex(_ key: UInt16) -> Int? {
        [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
         kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9].firstIndex(of: Int(key))
    }
    func chooseNumber(_ i: Int) {
        let items = visible
        guard (0..<9).contains(i), items.indices.contains(i) else { return }
        select(i)
        choose(items[i])
    }
    func select(_ i: Int) {
        navigating = true
        index = max(0, min(visible.count - 1, i))
    }
    func togglePreview() {
        if previewing { closePreview(); return }
        guard selected != nil, let screen = panel.screen else { return }
        shelfFrame = panel.frame
        var frame = shelfFrame
        frame.size.height = min(620, screen.visibleFrame.height - 32)
        if shelfFrame.midY > screen.visibleFrame.midY {
            frame.origin.y = shelfFrame.maxY - frame.height
        }
        previewing = true
        panel.setFrame(frame, display: true)
    }
    func closePreview() {
        guard previewing else { return }
        previewing = false
        navigating = true
        panel.setFrame(shelfFrame, display: panel.isVisible)
        focus += 1
    }
    func choose(_ clip: Clip, copyOnly: Bool = false) {
        if demo { note = "示例不会写入剪贴板。点「开启记录」开始使用。"; return }
        guard clip.write(pasteboard) else {note = "复制失败，请检查原文件是否还在"; return}
        lastChange = pasteboard.changeCount
        dismiss()
        if !copyOnly && prefs.paste { pasteIfSafe(to: destination, change: lastChange) }
    }
    func delete(_ item:Clip) {
        closePreview()
        history.remove(item.id)
        pruneHistory()
        persistHistory()
        index = max(0,min(index,visible.count-1))
    }
    func toggleWork(_ item: Clip) {
        if tab == .work { closePreview() }
        history.toggleWork(item.id)
        pruneHistory()
        persistHistory()
        index = min(index, max(0, visible.count - 1))
    }
    func favorite(_ item:Clip) {
        if tab == .favorites { closePreview() }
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
