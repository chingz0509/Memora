import AppKit

@MainActor extension Controller {
    func menuBarMenu() -> NSMenu {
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
        show()
        if panel.attachedSheet == nil, settingsWindow?.attachedSheet == nil { newDraft() }
    }

    @objc private func changeRecordingFromMenuBar() {
        if demo { show() }
        record()
    }
}
