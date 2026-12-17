import SwiftUI
import Carbon.HIToolbox

enum QuickPaste: UInt32, CaseIterable {
    case plain = 6, previous
    var combo: (Int, Int) { (self == .plain ? kVK_ANSI_V : kVK_ANSI_B, controlKey | optionKey) }
    var label: String { self == .plain ? "纯文本粘贴  ⌃⌥V" : "粘贴上一条  ⌃⌥B" }
}

@MainActor extension Controller {
    func installQuickKeys() {
        for key in quickKeys.values { UnregisterEventHotKey(key) }
        quickKeys.removeAll()
        quickWarning = ""
        guard !demo, prefs.quickPaste == true else { return }
        for action in QuickPaste.allCases {
            let combo = action.combo
            if combo == (prefs.hotkey.1, prefs.hotkey.2) || combo == (prefs.captureKey.1, prefs.captureKey.2) {
                quickWarning += action.label + " 与现有快捷键冲突。"
                continue
            }
            #if !PREVIEW
            var key: EventHotKeyRef?
            guard installedHandler, RegisterEventHotKey(UInt32(combo.0), UInt32(combo.1),
                EventHotKeyID(signature: 0x4D454D4F, id: action.rawValue),
                GetApplicationEventTarget(), 0, &key) == noErr, let key else {
                quickWarning += action.label + " 不可用。"
                continue
            }
            quickKeys[action] = key
            #endif
        }
    }

    func quickPaste(_ action: QuickPaste) {
        let target = targetApp
        let revision = pasteboard.changeCount
        requestAccess { [weak self] in
            guard let self else { return }
            defer { self.lockIfHidden() }
            guard self.targetApp?.processIdentifier == target?.processIdentifier else {
                self.feedback.display("目标应用已变化，请重试", success: false)
                return
            }
            self.performQuickPaste(action, revision: revision, target: target)
        }
    }

    func performQuickPaste(_ action: QuickPaste, revision: Int, target: NSRunningApplication?) {
        func fail(_ text: String) { feedback.display(text, success: false) }
        guard prefs.quickPaste == true, !demo, !locked, !interfaceLocked, pendingPaste == nil,
              !screenshot.active, panel?.isKeyWindow != true, settingsWindow?.isKeyWindow != true else {
            fail("请先完成当前操作，再回到目标应用")
            return
        }
        guard pasteboard.changeCount == revision else { fail("剪贴板已变化，请重试"); return }
        poll()
        let current = Clip.read(pasteboard, app: target?.bundleIdentifier ?? "", name: "")
        let item: Clip
        switch action {
        case .plain:
            guard let current, current.image == nil, current.files.isEmpty else {
                fail("剪贴板中没有可用的文字")
                return
            }
            item = current
        case .previous:
            // Use capture order, independent of pins, filters and manual ordering.
            guard let previous = history.clips.first(where: { !$0.expired && $0.identity != current?.identity }) else {
                fail("没有可用的上一条记录")
                return
            }
            item = previous
        }
        guard pasteboard.changeCount == revision, !item.expired else { fail("内容已变化，请重试"); return }
        guard item.write(pasteboard, plainOnly: action == .plain || prefs.plainByDefault == true) else {
            fail("无法复制，请检查文件是否存在")
            return
        }
        lastChange = pasteboard.changeCount
        scheduleAutoClear(lastChange)
        if action == .previous { recordUse(item.id) }
        pasteIfSafe(to: target, change: lastChange)
    }
}

struct QuickPasteSettings: View {
    @ObservedObject var model: Controller
    var body: some View {
        Toggle("全局快捷粘贴", isOn: Binding(get: { model.prefs.quickPaste == true }, set: {
            model.prefs.quickPaste = $0
            model.installQuickKeys()
        })).disabled(model.demo)
        Text("⌃⌥V 粘贴当前纯文本，⌃⌥B 粘贴最近一条不同的记录。会替换剪贴板。无需打开面板，缺少辅助功能权限时仅复制。")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        if !model.quickWarning.isEmpty { Text(model.quickWarning).foregroundStyle(.orange) }
    }
}
