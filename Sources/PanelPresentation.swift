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

    @objc func showFromMenuBar(_ sender: NSStatusBarButton) {
        let point = NSEvent.mouseLocation
        // Finish tracking the menu bar button before requesting keyboard focus.
        cancelPanelPresentation()
        let id = presentationID
        DispatchQueue.main.async { [weak self] in
            guard let self, id == self.presentationID else { return }
            self.show(under: point)
        }
    }

    func toggle() {
        if panel.isVisible && panel.isKeyWindow && panel.isOnActiveSpace && !NSApp.isHidden {
            dismiss()
        } else { show() }
    }

    func show(under point: NSPoint? = nil) {
        guard let panel, !screenshot.active else { lockIfHidden(); return }
        if interfaceLocked {
            requestAccess { [weak self] in self?.show(under: point) }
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
        let pointer = point ?? NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else { return }
        let origin = targetApp
        if !panel.isVisible || origin != nil { destination = origin }
        closePreview()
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
        panel.setFrame(Self.panelFrame(in: screen.visibleFrame, under: point, prefs: prefs, pointer: pointer), display: true)
        settlingPanel = true
        let id = presentationID
        panel.orderFrontRegardless()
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
