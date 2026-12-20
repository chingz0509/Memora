import AppKit

@MainActor extension Controller {
    func cancelPanelPresentation() {
        presentationID &+= 1
        settlingPanel = false
    }

    func windowDidResignKey(_ notification: Notification) {
        // The settings window shares this delegate. A queued notification from it
        // or a previous presentation must never close a newly requested panel.
        guard notification.object as? NSWindow === panel, !settlingPanel else { return }
        let id = presentationID
        DispatchQueue.main.async { [weak self] in
            guard let self, self.presentationID == id, !self.keepOpen,
                  self.panel.isVisible, !self.panel.isKeyWindow,
                  self.panel.attachedSheet == nil else { return }
            self.dismiss()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        show()
        return false
    }

    @objc func toggleFromMenuBar(_ sender: NSStatusBarButton) {
        // Finish tracking the menu bar button before requesting keyboard focus.
        let origin = targetApp
        cancelPanelPresentation()
        let id = presentationID
        DispatchQueue.main.async { [weak self] in
            guard let self, id == self.presentationID else { return }
            self.toggle(from: origin)
        }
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
        guard let target, !target.isTerminated, ownsForeground else { return }
        if #available(macOS 14.0, *) {
            NSApp.yieldActivation(to: target)
            target.activate(from: .current, options: [])
        } else {
            target.activate(options: [])
        }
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
        if needsPasteAccess && CGPreflightPostEventAccess() { needsPasteAccess = false }
        poll()
        pruneHistory()
        if !panel.isVisible {
            query = ""
            resetFilters()
            tab = .history
            navigating = false
            note = ""
        }
        if panel.isMiniaturized { panel.deminiaturize(nil) }
        panel.setFrame(Self.panelFrame(in: screen.visibleFrame, prefs: prefs, pointer: pointer), display: true)
        settlingPanel = true
        let id = presentationID
        #if !PREVIEW
        if #available(macOS 14.0, *) { NSApp.activate() }
        else { NSApp.activate(ignoringOtherApps: true) }
        #endif
        panel.makeKeyAndOrderFront(nil)
        focus += 1

        // AppKit can restore the previous key window at the end of launch or
        // status-item tracking. Retry once, never after an explicit dismissal.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            guard let self, self.presentationID == id else { return }
            self.settlingPanel = false
            guard !self.interfaceLocked, !self.screenshot.active, panel.attachedSheet == nil,
                  self.settingsWindow?.isKeyWindow != true, !panel.isMiniaturized,
                  !panel.isKeyWindow || !panel.isVisible || NSApp.isHidden else { return }
            if let origin, let current = self.targetApp, current.processIdentifier != origin.processIdentifier {
                if !self.keepOpen { self.dismiss() }
                return
            }
            if NSApp.isHidden { NSApp.unhideWithoutActivation() }
            panel.orderFrontRegardless()
            panel.makeKeyAndOrderFront(nil)
            self.focus += 1
        }
    }
}
