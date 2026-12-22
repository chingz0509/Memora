import SwiftUI
import LocalAuthentication
import Carbon.HIToolbox

final class Tray: NSPanel {
    override var canBecomeKey: Bool {true}
    #if ISOLATED_TESTS
    override func beginSheet(_ sheetWindow: NSWindow, completionHandler handler: ((NSApplication.ModalResponse) -> Void)? = nil) {
        IsolatedWindows.prepare(sheetWindow)
        super.beginSheet(sheetWindow, completionHandler: handler)
    }
    #endif
}
private let pressed: EventHandlerUPP = { _, event, _ in
    guard let event else {return OSStatus(eventNotHandledErr)}
    var id = EventHotKeyID()
    GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
    guard id.signature == 0x4D454D4F else {return OSStatus(eventNotHandledErr)}
    let action = id.id
    let origin = action == 1 ? NSWorkspace.shared.frontmostApplication : nil
    DispatchQueue.main.async {
        guard let controller = NSApp.delegate as? Controller else { return }
        switch action {
        case 1: controller.toggle(from: controller.externalTarget(origin))
        case 2: controller.captureRegion()
        case 3: controller.advanceSequence()
        default: break
        }
    }
    return noErr
}

@MainActor final class Controller: NSObject, ObservableObject, NSApplicationDelegate, NSWindowDelegate {
    @Published var interfaceLocked = false
    @Published var authContext: LAContext?
    var clearTimer: Timer?
    var clearRevision: Int?
    #if PREVIEW
    var simulatedAuthentication = false
    var pasteTestTargets: [NSRunningApplication] = []
    #endif
    @Published var skipNext = false { didSet { refreshStatus() } }
    @Published var expiryTarget: Clip?
    var outsidePanelClickMonitor: Any?
    @Published var keepOpen = false
    @Published var partialFiles: PartialFiles?
    var resultCache: (key: ResultKey, items: [Clip])?
    var deadlineTimer: Timer?
    @Published var history = History() { didSet { resultCache = nil; updateExpiryTimer() } }
    @Published var detailTarget: Clip?
    @Published var linkRequest: Clip?
    @Published var fetchingLinks: Set<UUID> = []
    @Published var sourceFilter: String? { didSet { resetResults() } }
    @Published var undoBatch: UndoBatch?
    @Published var undoProposal: UndoProposal?
    var undoTimer: Timer?
    @Published var memoTarget: Clip?
    @Published var dateFilter = DayFilter.all { didSet { resetResults() } }
    @Published var datePickerOpen = false
    @Published var sequenceIDs: [UUID] = []
    @Published var sequenceSession: UUID?
    var sequenceTarget: NSRunningApplication?
    var sequenceKey: EventHotKeyRef?
    @Published var sequenceShortcut = false
    @Published var groups: [ClipGroup] = [] { didSet { resultCache = nil } }
    @Published var newGroupPrompt = false
    @Published var groupName = ""
    var pendingGroupMembers: Set<UUID> = []
    var mergeSeparator: MergeSeparator {
        get { prefs.mergeSeparator.flatMap(MergeSeparator.init(rawValue:)) ?? .line }
        set { prefs.mergeSeparator = newValue.rawValue }
    }
    var mergeOrder: MergeOrder {
        get { prefs.mergeOrder.flatMap(MergeOrder.init(rawValue:)) ?? .selection }
        set { prefs.mergeOrder = newValue.rawValue }
    }
    @Published var selectionOrder: [UUID] = []
    private(set) var searchIntent = SearchIntent("")
    var matchQuery: String { searchIntent.text }
    @Published var query = "" {
        didSet {
            // Reattaching the field after preview may write back the same string.
            guard query != oldValue else { return }
            searchIntent = SearchIntent(query)
            endSelection()
            index = 0
            note = ""
            navigating = false
        }
    }
    @Published var tab: ShelfTab = .history { didSet { resetResults() } }
    @Published var kind: Kind? { didSet { resetResults() } }
    @Published var selecting = false
    @Published var markedIDs: Set<UUID> = []
    @Published var deletion: DeletionRequest?
    var anchorID: UUID?
    var draftContext: DraftContext?
    @Published var draft: String? {
        didSet { if draft == nil { draftContext = nil; discardPrompt = false } }
    }
    var resumeTimer: Timer?
    @Published var index = 0
    @Published private(set) var previewing = false
    private var shelfFrame = NSRect.zero
    var navigating = false
    @Published var recognizing = false
    @Published var demo = true
    @Published var firstRecordingPrompt = false
    var clearReview: LibraryReview?
    @Published var discardPrompt = false
    @Published var groupDrop: Clip?
    @Published var recoverySummary = ""
    @Published var recording = false
    @Published var focus = 0
    @Published var note = ""
    @Published var shortcut = false
    @Published var shortcutWarning = ""
    var presentationID = 0
    var settlingPanel = false
    var visible: [Clip] { filteredCards() }
    var selected: Clip? {
        let items = visible
        return items.indices.contains(index) ? items[index] : nil
    }
    var status: NSStatusItem!
    var panel: Tray!
    lazy var pasteboard = NSPasteboard.general
    var lastChange = 0 { didSet { pendingRead = nil } }
    private var pendingRead: (owner: pid_t?, attempts: Int)?
    var timer: Timer?
    private var fastPollingUntil: TimeInterval = 0
    @Published var capacityWarning = ""
    @Published var accessDenied = false
    @Published var recordingKey: ShortcutAction?
    @Published var keyHint = ""
    var hotKey: EventHotKeyRef?
    var captureHotKey: EventHotKeyRef?
    @Published var captureKeyAvailable = false
    @Published var needsCapturePermission = false
    let screenshot = RegionCapture()
    let feedback = ActionFeedback()
    @Published var pendingPaste: UUID?
    var systemShots: SystemShotMonitor?
    @Published var screenshotFolder: URL?
    @Published var screenshotWarning = ""
    var nextFolderCheck = Date.distantPast
    var monitor: Any?
    var settingsWindow: NSWindow?
    @Published var settingsPage = 0
    let updates = UpdateChecker()
    private var updateTimer: Timer?
    @Published var destination: NSRunningApplication?
    var expiry: Timer?
    var installedHandler = false
    let archive: Archive
    lazy var writer = ArchiveWriter(archive)
    @Published var locked = false
    @Published var storageMessage = ""
    @Published var saveFailed = false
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
        status.button?.action = #selector(handleMenuBarClick(_:))
        status.button?.sendAction(on: [.leftMouseUp,.rightMouseUp])
        refreshStatus()
        panel = Tray(contentRect: NSRect(x:0,y:0,width:960,height:324), styleMask:[.borderless,.fullSizeContentView], backing:.buffered, defer:false)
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
        backdrop.material = .popover
        backdrop.blendingMode = .behindWindow
        backdrop.state = .active
        backdrop.wantsLayer = true
        backdrop.layer?.cornerRadius = 19
        backdrop.layer?.cornerCurve = .continuous
        backdrop.layer?.masksToBounds = true
        #if ISOLATED_TESTS
        let host = IsolatedShelfHost(rootView: Shelf(model: self))
        #else
        let host = NSHostingView(rootView: Shelf(model: self))
        #endif
        host.sizingOptions = []
        host.frame = backdrop.bounds
        host.autoresizingMask = [.width, .height]
        backdrop.addSubview(host)
        panel.contentView = backdrop
        let routeKey: (NSEvent) -> NSEvent? = { [weak self] event in
                if let self, let capture = self.recordingKey, let window = self.settingsWindow,
                   self.acceptsInput(window), event.window === window, window.attachedSheet == nil {
                    self.captureCombination(event, for: capture)
                    return nil
                }
                guard let self, event.window === self.panel, self.acceptsInput(self.panel), self.panel.attachedSheet == nil,
                     (self.panel.firstResponder as? NSTextView)?.hasMarkedText() != true else {return event}
                let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                if self.blocksDemoShortcut(event.keyCode, modifiers: mods) {
                    self.note = "示例不读写剪贴板。点「开启记录」后即可使用。"
                    return nil
                }
                if self.draft != nil { return self.handleEditorKey(event) }
                if mods == .command, event.keyCode == kVK_ANSI_Z, self.undoBatch != nil,
                   self.query.isEmpty || self.navigating || self.selecting {
                    if !event.isARepeat { self.undoDeletion() }
                    return nil
                }
                if self.selecting {
                    if mods.contains(.command) {
                        switch event.keyCode {
                        case 0: self.markAll()
                        case 8: if !event.isARepeat && mods == .command { self.copySelection() }
                        case 35: if !event.isARepeat && mods == .command { self.pinSelection() }
                        case 2: if !event.isARepeat && mods == .command { self.toggleSelectedFavorites() }
                        case 51: if !event.isARepeat { self.requestDeletion() }
                        case 13: self.dismiss()
                        case 12: NSApp.terminate(nil)
                        default: return nil
                        }
                    } else {
                        switch event.keyCode {
                        case 53: self.endSelection(); self.focus += 1
                        case 49: if !event.isARepeat, let item = self.selected { self.mark(item) }
                        case 123,124,125,126:
                            let delta = (event.keyCode == 123 || event.keyCode == 126) ? -1 : 1
                            self.select(self.index + delta)
                            if mods.contains(.shift), let item = self.selected { self.mark(item, range: true) }
                        default: break
                        }
                    }
                    return nil
                }
                if mods.contains(.command) {
                    if mods == .command, [kVK_Return, kVK_ANSI_KeypadEnter].contains(Int(event.keyCode)),
                       let item = self.selected, item.recognizedText != nil, !self.demo {
                        if !event.isARepeat { self.copyRecognizedText(item) }
                        return nil
                    }
                    if !self.previewing && !self.navigating {
                        // Repeating Command-Delete must never continue into history after clearing the field.
                        if !self.query.isEmpty && event.keyCode == kVK_Delete {
                            if !event.isARepeat { self.clearQuery() }
                            return nil
                        }
                        if !self.query.isEmpty || event.keyCode != kVK_ANSI_C {
                            if self.routeTextShortcut(event) { return nil }
                            if event.keyCode == kVK_ANSI_C { return event }
                        }
                    }
                    if mods.intersection([.command,.shift,.option,.control]) == .command,
                       let i = Self.shortcutIndex(event.keyCode) {
                        if !event.isARepeat { self.chooseNumber(i) }
                        return nil
                    }
                    switch event.keyCode {
                    case UInt16(kVK_ANSI_C) where mods == .command && !self.previewing:
                        if !event.isARepeat, let clip = self.selected { self.choose(clip, copyOnly: true) }
                    case UInt16(kVK_ANSI_P) where mods == .command:
                        if !event.isARepeat, let clip = self.selected { self.togglePin(clip) }
                    case UInt16(kVK_ANSI_E):
                        if !event.isARepeat, let clip = self.selected { self.startEditing(clip) }
                    case UInt16(kVK_ANSI_N) where mods == .command:
                        if !event.isARepeat { self.newDraft() }
                    case 43: self.openSettings()
                    case 3:
                        self.closePreview()
                        self.navigating = false
                        self.focus += 1
                    case UInt16(kVK_ANSI_Y): if !event.isARepeat { self.togglePreview() }
                    case 2:
                        if !event.isARepeat, let item = self.selected {
                            if mods.contains(.shift) { self.toggleWork(item) }
                            else { self.favorite(item) }
                        }
                    case 51: if !event.isARepeat && mods == .command, let item = self.selected {self.delete(item)}
                    case 13: self.dismiss()
                    case 12: NSApp.terminate(nil)
                    default: return event
                    }
                    return nil
                }
                switch event.keyCode {
                case 53:
                    if event.isARepeat { return nil }
                    if self.previewing { self.closePreview() }
                    else if !self.query.isEmpty { self.clearQuery() }
                    else if self.hasFilters { self.resetFilters(); self.focus += 1 }
                    else { self.dismiss() }
                case UInt16(kVK_Space):
                    guard mods.intersection([.shift,.option,.control]).isEmpty,
                          self.previewing || self.query.isEmpty || self.navigating else { return event }
                    if !event.isARepeat { self.togglePreview() }
                case 36,76:
                    if event.isARepeat { return nil }
                    if let item = self.selected {
                        if self.sequenceSession != nil && !self.previewing {
                            self.toggleSequenceItem(item)
                        } else {
                            self.choose(item, plainOnly: mods.contains(.shift) ? true : mods.contains(.option) ? false : nil)
                        }
                    }
                case 123,124,125,126:
                    if !self.previewing && !self.navigating && !self.query.isEmpty && (event.keyCode == 123 || event.keyCode == 124) {
                        self.navigating = false
                        return event
                    }
                    let delta = (event.keyCode == 123 || event.keyCode == 126) ? -1 : 1
                    self.select(self.index + delta)
                default: return event
                }
                return nil
        }
        #if ISOLATED_TESTS
        monitor = IsolatedWindows.monitor(routeKey)
        #else
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: routeKey)
        #endif
        observePrivacy()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(frontmostChanged),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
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
        guard !interfaceLocked, demo || locked || prefs.silentLaunch != true else { return }
        let launchID = presentationID
        DispatchQueue.main.async { [weak self] in
            guard let self, self.presentationID == launchID else { return }
            self.show()
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        validateDraft()
        if draftChanged {
            let alert = NSAlert()
            alert.messageText = "草稿尚未保存"
            alert.informativeText = "退出会丢弃未保存的修改。取消退出后可回到面板继续编辑或保存。"
            alert.addButton(withTitle: "取消退出")
            alert.addButton(withTitle: "丢弃并退出")
            if alert.runModal() != .alertSecondButtonReturn { return .terminateCancel }
        }
        screenshot.cancel()
        guard !demo, !writer.flush() || (locked && !history.clips.isEmpty) else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "部分记录未能保存"
        alert.informativeText = "退出可能丢失更改。请检查钥匙串和磁盘空间。"
        alert.addButton(withTitle: "取消")
        alert.addButton(withTitle: "仍然退出")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
    func refreshStatus() {
        guard status != nil else { return }
        status.button?.image = Brand.statusImage(side: 19, filled: recording)
        let state = skipNext ? "将跳过下一次复制" : recording ? "正在记录" : pauseHint ?? "未记录"
        let label = shortcut ? "打开 Memora  " + prefs.hotkey.0 : "打开 Memora"
        status.button?.toolTip = shortcutWarning.isEmpty ? label + " · " + state : shortcutWarning + "，点此打开面板"
        status.button?.setAccessibilityLabel("打开 Memora")
    }
    func installKey() {
        #if !PREVIEW
        if !installedHandler {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            installedHandler = InstallEventHandler(GetApplicationEventTarget(), pressed, 1, &spec, nil, nil) == noErr
        }
        #if ISOLATED_TESTS
        let key = IsolatedWindows.panelKey
        #else
        let key = prefs.hotkey
        #endif
        if let old = hotKey { UnregisterEventHotKey(old); hotKey = nil }
        let registered = installedHandler && RegisterEventHotKey(UInt32(key.1), UInt32(key.2),
            EventHotKeyID(signature: 0x4D454D4F, id: 1), GetApplicationEventTarget(),
            UInt32(kEventHotKeyExclusive), &hotKey) == noErr && hotKey != nil
        reportPanelKey(registered)
        #endif
    }

    func reportPanelKey(_ registered: Bool) {
        shortcut = registered
        shortcutWarning = registered ? "" : prefs.hotkey.0 + " 唤出快捷键不可用"
        refreshStatus()
    }

    func retryPanelKey() {
        keyHint = ""
        installKey()
        if shortcut { note = prefs.hotkey.0 + " 现在可用" }
    }

    func installCaptureKey() {
        if let old = captureHotKey { UnregisterEventHotKey(old); captureHotKey = nil }
        captureKeyAvailable = false
        let key = prefs.captureKey
        guard !demo, installedHandler, key.2 != 0 else { return }
        captureKeyAvailable = RegisterEventHotKey(UInt32(key.1), UInt32(key.2),
            EventHotKeyID(signature: 0x4D454D4F, id: 2), GetApplicationEventTarget(), 0, &captureHotKey) == noErr
    }
    var recordingActionTitle: String {
        if locked { return "解锁历史…" }
        if demo { return "开启记录…" }
        return recording ? "暂停记录" : "继续记录"
    }

    func record() {
        guard !locked else {
            if panel != nil { showHistorySettings() }
            return
        }
        if demo {
            firstRecordingPrompt = true
            return
        }
        if interfaceLocked && !recording {
            requestAccess { [weak self] in self?.record(); self?.lockIfHidden() }
            return
        }
        let enabling = !recording
        if enabling { prefs.manuallyPaused = nil }
        cancelResume()
        setRecording(enabling)
        let message = enabling ? "已继续记录" : pauseMessage
        if panel?.isVisible == true { note = message }
        else { feedback.display(message) }
    }
    func setRecording(_ enabled: Bool) {
        guard enabled != recording, !demo, !locked else { return }
        timer?.invalidate()
        timer = nil
        recording = enabled
        note = ""
        refreshStatus()
        refreshSystemShots()
        if recording {
            lastChange = pasteboard.changeCount
            fastPollingUntil = ProcessInfo.processInfo.systemUptime + 1.5
            schedulePoll()
        } else {
            skipNext = false
            pendingRead = nil
            accessDenied = false
        }
    }
    private func schedulePoll() {
        // Start fast too: waiting for the first slow poll loses the head of a burst.
        let interval = ProcessInfo.processInfo.systemUptime < fastPollingUntil ? 0.02 : 0.06
        guard timer?.timeInterval != interval else { return }
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        t.tolerance = interval * 0.1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    func poll() {
        guard recording, !demo, !locked, !screenshot.active else {return}
        refreshSystemShotsIfNeeded()
        let pb = pasteboard
        let count = pb.changeCount
        if timer != nil {
            if count != lastChange { fastPollingUntil = ProcessInfo.processInfo.systemUptime + 1.5 }
            schedulePoll()
        }
        let retry = count == lastChange ? pendingRead : nil
        guard count != lastChange || retry != nil else {return}
        lastChange = count
        let app = NSWorkspace.shared.frontmostApplication
        if let retry, retry.owner != app?.processIdentifier { return }
        if let id = app?.bundleIdentifier, prefs.excluded[id] != nil { return }
        if #available(macOS 15.4, *) {
            let denied = pb.accessBehavior == .alwaysDeny
            if denied != accessDenied {
                accessDenied = denied
                if denied { feedback.display("无法读取剪贴板，请检查系统访问权限", success: false) }
            }
            if accessDenied { return }
        }
        // A writer can claim the pasteboard before publishing any types.
        // Retry only an empty revision, with the same foreground app.
        let attempts = retry?.attempts ?? 0
        if attempts < 2, pb.types?.isEmpty != false {
            pendingRead = (app?.processIdentifier, attempts + 1)
            return
        }
        guard Clipboard.allowsReading(pb, app: app?.bundleIdentifier ?? "") else { return }
        scheduleAutoClear(count)
        if consumeSkip() { return }
        let types = pb.types ?? []
        if types.contains(.fileURL) {
            guard prefs.records(.files) else { return }
        } else if !prefs.records(.picture) && (types.contains(.png) || types.contains(.tiff)) {
            return
        }
        var partial: String?
        guard var clip = Clipboard.read(pb, app:app?.bundleIdentifier ?? "", name:app?.localizedName ?? "其他应用",
                                  partial: { partial = $0 }, rejected: { reason in
            guard pb.changeCount == count else { return }
            self.capacityWarning = reason + "，未收录"
            self.feedback.display(self.capacityWarning, success: false)
        }),
              recording, lastChange == count, pb.changeCount == count else {return}
        guard prefs.accepts(clip) else { return }
        if prefs.filterSensitive == true && clip.containsSensitiveText {
            feedback.display("已跳过可能敏感的文字")
            return
        }
        clip.sourceIcon = app?.icon
        if insertClip(clip), let partial { feedback.display(partial, success: false) }
    }
    @discardableResult
    func insertClip(_ clip: Clip) -> Bool {
        guard !locked else { return false }
        if history.clips.contains(where: \.expired) { pruneHistory() }
        let previous = (previewing || !query.isEmpty || (navigating && panel?.isVisible == true)) ? selected : nil
        guard history.insert(clip, promoteUsed: prefs.promoteUsed == true) else {
            capacityWarning = "空间不足，上一条未收录。请检查历史记录设置。"
            feedback.display(capacityWarning, success: false)
            return false
        }
        capacityWarning = ""
        let previousCount = markedIDs.count
        reconcileSelection()
        if markedIDs.count < previousCount {
            note = "部分记录已被清理或不再符合筛选，请核对选中项"
        }
        if let previous, let position = visible.firstIndex(where: { $0.id == previous.id }) {
            index = position
        } else {
            index = 0
            if previewing && selected?.identity != previous?.identity { closePreview() }
        }
        if prefs.storage != .favorites || history.clips.first?.star == true { persistHistory() }
        recognizeNextImage()
        return true
    }
    func dismiss() { dismiss(restoringFocus: true) }

    func dismiss(restoringFocus: Bool) {
        let wasKey = panel.isKeyWindow
        cancelPanelPresentation()
        stopMonitoringPanelClicks()
        panel.orderOut(nil)
        lockIfHidden()
        endSelection()
        closePreview()
        if restoringFocus && wasKey { restoreFocus(to: destination) }
    }
    static func shortcutIndex(_ key: UInt16) -> Int? {
        [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
         kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9].firstIndex(of: Int(key))
    }
    func chooseNumber(_ i: Int) {
        let items = visible
        guard (0..<9).contains(i), items.indices.contains(i) else { return }
        select(i)
        if sequenceSession != nil && !previewing { toggleSequenceItem(items[i]) }
        else { choose(items[i]) }
    }
    func select(_ i: Int) {
        navigating = true
        index = max(0, min(visible.count - 1, i))
        if !selecting { anchorID = selected?.id }
    }
    func togglePreview() {
        if previewing { closePreview(); return }
        guard selected != nil, let screen = panel.screen else { return }
        shelfFrame = panel.frame
        var frame = shelfFrame
        frame.size.height = min(620, screen.visibleFrame.height - 32)
        frame.origin.y = min(max(frame.minY, screen.visibleFrame.minY + 8), screen.visibleFrame.maxY - frame.height - 8)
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
    @discardableResult func choose(_ clip: Clip, copyOnly: Bool = false, plainOnly: Bool? = nil,
                                   sequenceID: UUID? = nil, copyFeedback: String = "已复制") -> Bool {
        guard !interfaceLocked, !locked, !clip.expired else { return false }
        if demo { note = "示例不会写入剪贴板。点「开启记录」开始使用。"; return false }
        let plain = plainOnly ?? prefs.plainByDefault ?? false
        if !copyOnly && prefs.directPaste {
            guard clip.files.isEmpty || clip.availableFiles == clip.files else {
                reportPasteFailure("找不到原文件")
                return false
            }
            poll()
            let target = sequenceID == nil ? destination : sequenceTarget
            if sequenceID != nil, destination?.processIdentifier != target?.processIdentifier, ownsForeground {
                reportPasteFailure("请回到创建队列的应用后继续")
                return false
            }
            return paste(clip, plainOnly: plain, to: target, sequenceID: sequenceID)
        }
        if !clip.files.isEmpty, offerAvailableFiles(clip, reveal: false, session: sequenceID == nil ? nil : sequenceSession) { return false }
        poll()
        guard writeClipToClipboard(clip, plainOnly: plain) else {
            note = clip.files.isEmpty ? "复制失败，请重试" : "复制失败，请检查原文件是否还在"
            return false
        }
        recordUse(clip.id)
        if let sequenceID, sequenceIDs.first == sequenceID { skipSequence() }
        if keepOpen { endSelection() }
        else { dismiss() }
        feedback.display(copyFeedback)
        return true
    }
    func toggleWork(_ item: Clip) {
        changeProtection(item, work: true)
    }
    func favorite(_ item:Clip) {
        guard !locked, deletion == nil, !selecting else { return }
        if !demo, prefs.storage == .favorites, let current = history.clips.first(where: { $0.id == item.id && $0.star }) {
            deletion = DeletionRequest(action: .unstarSingle, clips: [current])
            return
        }
        changeProtection(item, work: false)
    }
    private func changeProtection(_ item: Clip, work: Bool) {
        let previous = selected?.id
        guard history.clips.contains(where: { $0.id == item.id }) else { return }
        guard work ? history.toggleWork(item.id) : history.toggle(item.id) else {
            note = !work && !item.star ? "收藏空间已满，未加星" : "历史空间不足，请先清理或提高上限"
            return
        }
        if tab == (work ? .work : .favorites) { closePreview() }
        if let updated = history.clips.first(where: { $0.id == item.id }) {
            if !demo {
                if work { note = updated.work ? "已加入工作" + storageOutcome(for: [updated]) : "已移出工作" }
                else { note = favoriteMessage(starred: updated.star, count: 1) }
            }
            if !updated.protected {
                capacityWarning = ""
                if prefs.storage == .all && prefs.days > 0 && updated.expiresAt == nil { note = "已移回普通记录，保留期从现在起算（\(prefs.days) 天）" }
            }
        }
        pruneHistory()
        persistHistory()
        refreshResults(keeping: previous)
    }
}
#if !PREVIEW && !LAUNCH_TESTS
@main struct MemoraApp {
    @MainActor static func main() async {
        let identifier = Bundle.main.bundleIdentifier ?? "local.memora.clipboard"
        let directory = Archive.local.url.deletingLastPathComponent()
        let lock: Int32?
        do {
            lock = try InstanceLock.acquire(at: directory.appendingPathComponent(identifier + ".instance.lock"))
        } catch {
            if await reopen(existingInstance(identifier)) { return }
            let alert = NSAlert()
            alert.messageText = "无法打开 Memora"
            alert.informativeText = "请检查「资源库 → Application Support → Memora」是否可写，然后再打开。"
            alert.runModal()
            return
        }
        guard let lock else {
            _ = await reopen(existingInstance(identifier))
            return
        }
        defer { close(lock) }
        // Builds that predate the lock may already be running during an upgrade.
        if await reopen(existingInstance(identifier, finishedOnly: true)) { return }
        run()
    }

    @MainActor private static func existingInstance(_ identifier: String, finishedOnly: Bool = false) -> NSRunningApplication? {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .filter { $0.processIdentifier != ownPID && !$0.isTerminated && (!finishedOnly || $0.isFinishedLaunching) }
            .min { ($0.launchDate ?? .distantPast) < ($1.launchDate ?? .distantPast) }
    }

    @MainActor private static func reopen(_ existing: NSRunningApplication?) async -> Bool {
        guard let existing, let url = existing.bundleURL else { return false }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = false
        configuration.activates = true
        _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        // A failed reopen should still leave the existing session in charge.
        return !existing.isTerminated
    }

    @MainActor private static func run() {
        let app = NSApplication.shared
        let controller = Controller()
        app.setActivationPolicy(.accessory)
        app.delegate = controller
        withExtendedLifetime(controller) { app.run() }
    }
}
#endif
