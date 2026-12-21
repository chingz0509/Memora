import AppKit

@MainActor extension Controller: NSMenuDelegate {
    @objc func handleMenuBarClick(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp ||
            (event?.type == .leftMouseUp && event?.modifierFlags.contains(.control) == true) {
            let menu = menuBarMenu()
            menu.delegate = self
            status.menu = menu
            sender.performClick(nil)
            return
        }

        // Finish tracking the menu bar button before requesting keyboard focus.
        let origin = targetApp
        cancelPanelPresentation()
        let id = presentationID
        DispatchQueue.main.async { [weak self] in
            guard let self, id == self.presentationID else { return }
            self.toggle(from: origin)
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        if status?.menu === menu { status.menu = nil }
    }

    private func menuBarMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            return item
        }

        menu.addItem(item("关于 Memora", #selector(showAbout)))
        menu.addItem(.separator())

        let draft = item("新建文字记录…", #selector(newDraftFromMenuBar), key: "n")
        draft.isEnabled = !demo && !locked
        menu.addItem(draft)
        menu.addItem(item("设置…", #selector(openSettings), key: ","))
        menu.addItem(.separator())

        menu.addItem(item(recordingActionTitle, #selector(changeRecordingFromMenuBar)))
        let quit = NSMenuItem(title: "退出 Memora", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
        menu.addItem(quit)
        return menu
    }

    @objc private func newDraftFromMenuBar() {
        if interfaceLocked {
            requestAccess { [weak self] in self?.newDraftFromMenuBar() }
            return
        }
        show()
        if panel.attachedSheet == nil, settingsWindow?.attachedSheet == nil { newDraft() }
    }

    @objc private func changeRecordingFromMenuBar() {
        if demo { show() }
        record()
    }
}
