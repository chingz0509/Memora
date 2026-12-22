import AppKit

@MainActor extension Controller {
    func acceptsInput(_ window: NSWindow) -> Bool {
        #if ISOLATED_TESTS
        return IsolatedWindows.acceptsInput(window)
        #else
        return window.isKeyWindow
        #endif
    }

    // A pinned panel can be reused from a different app without another show().
    @objc func frontmostChanged(_ notification: Notification) {
        guard keepOpen, panel?.isVisible == true, !interfaceLocked,
              let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let target = externalTarget(app) else { return }
        destination = target
    }

    static let shelfHeight: CGFloat = 264

    static func panelFrame(in rect: NSRect) -> NSRect {
        let inset = min(16, rect.width / 2, rect.height / 2)
        return NSRect(x: rect.minX + inset, y: rect.minY + inset,
                      width: max(1, rect.width - inset * 2),
                      height: max(1, min(shelfHeight, rect.height - inset * 2)))
    }

    func cancelPanelPresentation() {
        presentationID &+= 1
        settlingPanel = false
    }

    func windowDidResignKey(_ notification: Notification) {
        if notification.object as? NSWindow === settingsWindow {
            recordingKey = nil
            return
        }
        // The settings window shares this delegate. A queued notification from it
        // or a previous presentation must never close a newly requested panel.
        guard notification.object as? NSWindow === panel, !settlingPanel else { return }
        let id = presentationID
        DispatchQueue.main.async { [weak self] in
            guard let self, self.presentationID == id, !self.panel.isKeyWindow else { return }
            self.dismissUnpinnedPanel()
        }
    }

    func applicationDidResignActive(_ notification: Notification) {
        // Status-item tracking can deactivate the app while presentation is still settling.
        guard !settlingPanel else { return }
        let id = presentationID
        DispatchQueue.main.async { [weak self] in
            guard let self, self.presentationID == id, !NSApp.isActive else { return }
            self.dismissUnpinnedPanel()
        }
    }

    private func dismissUnpinnedPanel() {
        guard let panel, !keepOpen, panel.attachedSheet == nil,
              panel.isVisible || outsidePanelClickMonitor != nil else { return }
        dismiss(restoringFocus: false)
    }

    private func monitorOutsidePanelClicks() {
        #if !PREVIEW && !ISOLATED_TESTS
        guard outsidePanelClickMonitor == nil else { return }
        outsidePanelClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let panel = self.panel else { return }
                let point = NSEvent.mouseLocation
                guard !panel.frame.contains(point), !self.isOverStatusItem(point) else { return }
                self.dismissUnpinnedPanel()
            }
        }
        #endif
    }

    private func isOverStatusItem(_ point: NSPoint) -> Bool {
        guard let button = status?.button, let window = button.window else { return false }
        return window.convertToScreen(button.convert(button.bounds, to: nil)).contains(point)
    }

    func stopMonitoringPanelClicks() {
        if let monitor = outsidePanelClickMonitor { NSEvent.removeMonitor(monitor) }
        outsidePanelClickMonitor = nil
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return false
    }

    func toggle() { toggle(from: targetApp) }

    func toggle(from origin: NSRunningApplication?) {
        guard let panel else { return }
        if panel.isVisible && panel.isOnActiveSpace && !NSApp.isHidden && panel.attachedSheet == nil {
            dismiss()
        } else { show(from: origin) }
    }

    func show() { show(from: targetApp) }

    func restoreFocus(to target: NSRunningApplication?) {
        #if ISOLATED_TESTS
        return
        #else
        guard let target, !target.isTerminated, ownsForeground else { return }
        if #available(macOS 14.0, *) {
            NSApp.yieldActivation(to: target)
            target.activate(from: .current, options: [])
        } else {
            target.activate(options: [])
        }
        #endif
    }

    var ownsForeground: Bool {
        NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier
    }

    private func show(from origin: NSRunningApplication?) {
        guard let panel, !screenshot.active else { lockIfHidden(); return }
        if interfaceLocked {
            requestAccess { [weak self] in self?.show(from: origin) }
            return
        }
        cancelPanelPresentation()
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        for owner in [panel, settingsWindow].compactMap({ $0 }) {
            if let sheet = owner.attachedSheet {
                owner.orderFrontRegardless()
                sheet.makeKeyAndOrderFront(nil)
                return
            }
        }
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else { return }
        if !panel.isVisible || origin != nil { destination = origin }
        closePreview()
        poll()
        pruneHistory()
        if !panel.isVisible {
            // Only fade the rendered shelf. Keep the window and its hit targets in place.
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 0.72
                fade.toValue = 1
                fade.duration = 0.14
                fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.contentView?.layer?.add(fade, forKey: "shelfAppearance")
            }
            query = ""
            resetFilters()
            tab = .history
            navigating = false
            note = ""
        }
        if panel.isMiniaturized { panel.deminiaturize(nil) }
        panel.setFrame(Self.panelFrame(in: screen.visibleFrame), display: true)
        settlingPanel = true
        let id = presentationID
        monitorOutsidePanelClicks()
        focusPanel(panel)

        // AppKit can restore the previous key window at the end of launch or
        // status-item tracking. Retry once, never after an explicit dismissal.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self, self.presentationID == id else { return }
            self.settlingPanel = false
            guard !self.screenshot.active, panel.attachedSheet == nil,
                  self.settingsWindow?.isKeyWindow != true, !panel.isMiniaturized,
                  !self.acceptsInput(panel) || !panel.isVisible || NSApp.isHidden else { return }
            if let origin, let current = self.targetApp, current.processIdentifier != origin.processIdentifier {
                self.dismissUnpinnedPanel()
                return
            }
            if NSApp.isHidden { NSApp.unhideWithoutActivation() }
            self.focusPanel(panel)
        }
    }

    private func focusPanel(_ panel: NSPanel) {
        #if (!PREVIEW || PASTE_FOCUS_TESTS) && !ISOLATED_TESTS
        if #available(macOS 14.0, *) { NSApp.activate() }
        else { NSApp.activate(ignoringOtherApps: true) }
        #endif
        #if ISOLATED_TESTS
        IsolatedWindows.show(panel)
        #else
        panel.orderFrontRegardless()
        panel.makeKeyAndOrderFront(nil)
        #endif
        focus += 1
    }
}
