import SwiftUI
import Carbon.HIToolbox

struct RecordedKey: Codable, Equatable {
    var code: Int
    var mask: Int
    var label: String
    var tuple: (String, Int, Int) { (label, code, mask) }

    static func make(code: Int, flags: NSEvent.ModifierFlags) -> RecordedKey? {
        let names = [0:"A",1:"S",2:"D",3:"F",4:"H",5:"G",6:"Z",7:"X",8:"C",9:"V",11:"B",12:"Q",13:"W",
                     14:"E",15:"R",16:"Y",17:"T",18:"1",19:"2",20:"3",21:"4",22:"6",23:"5",24:"=",25:"9",
                     26:"7",27:"-",28:"8",29:"0",30:"]",31:"O",32:"U",33:"[",34:"I",35:"P",36:"↩",37:"L",
                     38:"J",39:"'",40:"K",41:";",42:"\\",43:",",44:"/",45:"N",46:"M",47:".",48:"⇥",49:"空格",
                     50:"\u{60}",96:"F5",97:"F6",98:"F7",99:"F3",100:"F8",101:"F9",103:"F11",109:"F10",
                     111:"F12",118:"F4",120:"F2",122:"F1",123:"←",124:"→",125:"↓",126:"↑"]
        guard let name = names[code], !flags.intersection([.control,.option,.command]).isEmpty else { return nil }
        var mask = 0
        var label = ""
        let modifiers: [(NSEvent.ModifierFlags,Int,String)] = [
            (.control,controlKey,"⌃"),(.option,optionKey,"⌥"),(.shift,shiftKey,"⇧"),(.command,cmdKey,"⌘")]
        for (flag,bit,symbol) in modifiers where flags.contains(flag) {
            mask |= bit
            label += symbol
        }
        return RecordedKey(code: code, mask: mask, label: label + name)
    }
}

enum PanelPosition: String, CaseIterable {
    case bottom = "屏幕底部", center = "屏幕中央", top = "屏幕顶部", pointer = "鼠标附近"
}

extension Preferences {
    var height: CGFloat { CGFloat(min(484, max(260, panelHeight ?? 264))) }
    var placement: PanelPosition { panelPosition.flatMap(PanelPosition.init(rawValue:)) ?? .bottom }
}

@MainActor extension Controller {
    func captureCombination(_ event: NSEvent, forCapture: Bool) {
        guard !event.isARepeat else { return }
        if event.keyCode == kVK_Escape { recordingKey = nil; keyHint = ""; return }
        guard let key = RecordedKey.make(code: Int(event.keyCode), flags: event.modifierFlags) else {
            keyHint = "请按住 ⌘、⌥ 或 ⌃，再按字母、数字、方向键或功能键。"
            return
        }
        setCombination(key, preset: nil, forCapture: forCapture)
    }

    func setCombination(_ key: RecordedKey?, preset: Int?, forCapture: Bool) {
        var next = prefs
        recordingKey = nil
        if forCapture {
            next.customCaptureKey = key
            if let preset { next.captureShortcut = preset }
        } else {
            next.customPanelKey = key
            if let preset { next.shortcut = preset }
        }
        let desired = forCapture ? next.captureKey : next.hotkey
        let other = forCapture ? next.hotkey : next.captureKey
        if prefs.quickPaste == true && QuickPaste.allCases.contains(where: { $0.combo == (desired.1, desired.2) }) {
            keyHint = "与全局快捷粘贴冲突，请换一个组合。"
            return
        }
        if prefs.privacyKeys == true && ((desired.1,desired.2) == Self.pauseKey || (desired.1,desired.2) == Self.skipKey) {
            keyHint = "与隐私快捷键冲突，请换一个组合。"
            return
        }
        guard (desired.1,desired.2) != (other.1,other.2), (desired.1,desired.2) != Self.nextKey else {
            keyHint = "与面板、截图或顺序粘贴快捷键重复，已保留原设置。"
            return
        }
        let original = prefs
        prefs = next
        keyHint = ""
        #if !PREVIEW
        if !forCapture || !demo {
            if forCapture { installCaptureKey(); installQuickKeys() } else { installKey() }
            if desired.2 != 0 && !(forCapture ? captureKeyAvailable : shortcut) {
                prefs = original
                if forCapture { installCaptureKey(); installQuickKeys() } else { installKey() }
                keyHint = "系统未能注册此组合，已恢复原设置。"
            }
        }
        #endif
    }

    static func panelFrame(in rect: NSRect, prefs: Preferences = Preferences(),
                           pointer: NSPoint? = nil) -> NSRect {
        let availableWidth = max(1, rect.width - 32)
        let customWidth = prefs.panelWidth.map { CGFloat(min(1680, max(620, $0))) }
        let width = min(customWidth ?? (prefs.placement == .bottom ? availableWidth : 1190), availableWidth)
        let height = min(prefs.height, max(1, rect.height - 32))
        let cursor = prefs.placement == .pointer ? pointer : nil
        let x = (cursor?.x ?? rect.midX) - width / 2
        let y: CGFloat
        switch prefs.placement {
        case .bottom: y = rect.minY + 16
        case .center: y = rect.midY - height / 2
        case .top: y = rect.maxY - height - 16
        case .pointer: y = (cursor?.y ?? rect.midY) - height - 12
        }
        return NSRect(x: min(max(x, rect.minX + 16), rect.maxX - width - 16),
                      y: min(max(y, rect.minY + 8), rect.maxY - height - 8), width: width, height: height)
    }
}

struct ShortcutControls: View {
    @ObservedObject var model: Controller
    private func row(capture: Bool) -> some View {
        let presets = capture ? Preferences.captureKeys : Preferences.keys
        let active = model.recordingKey == capture
        return HStack {
            Text(capture ? "区域截图" : "呼出面板")
            Spacer()
            Menu(capture ? model.prefs.captureKey.0 : model.prefs.hotkey.0) {
                ForEach(presets.indices, id: \.self) { i in
                    Button(presets[i].0) { model.setCombination(nil, preset: i, forCapture: capture) }
                }
            }.fixedSize()
            Button(active ? "取消" : "录制…") {
                model.recordingKey = active ? nil : capture
                model.keyHint = ""
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row(capture: false)
            row(capture: true)
            if model.recordingKey != nil {
                Text("请按组合键，Esc 取消。按键名称按美式键位显示。").foregroundStyle(Color.accentColor)
            }
            if !model.keyHint.isEmpty { Text(model.keyHint).foregroundStyle(.orange) }
            if !model.shortcutWarning.isEmpty {
                HStack {
                    Text(model.shortcutWarning + "，请更换组合或重试。").foregroundStyle(.orange)
                    Button("重试", action: model.retryPanelKey)
                }
            }
            if !model.demo && model.prefs.captureKey.2 != 0 && !model.captureKeyAvailable {
                Text("截图快捷键不可用，请换一个组合。").foregroundStyle(.orange)
            }
        }.onDisappear { model.recordingKey = nil }
         .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { notice in
             if let window = notice.object as? NSWindow, window === model.settingsWindow { model.recordingKey = nil }
         }
    }
}

struct PanelControls: View {
    @ObservedObject var model: Controller
    var body: some View {
        SettingsGroup("面板大小与位置") {
            let widthLabel = model.prefs.panelWidth.map { "\($0) pt" } ?? "自动"
            Stepper("宽度  \(widthLabel)", value: Binding(
                get: {
                    if let width = model.prefs.panelWidth { return width }
                    let screen = model.settingsWindow?.screen ?? NSScreen.main
                    let available = Int((screen?.visibleFrame.width ?? 1222) - 32)
                    return min(1680, max(620, model.prefs.placement == .bottom ? available : 1190))
                }, set: { model.prefs.panelWidth = $0 }), in: 620...1680, step: 10)
            Stepper("高度  \(Int(model.prefs.height)) pt", value: Binding(
                get: { Int(model.prefs.height) }, set: { model.prefs.panelHeight = $0 }), in: 260...484, step: 10)
            Picker("呼出位置", selection: Binding(get: { model.prefs.placement }, set: { model.prefs.panelPosition = $0.rawValue })) {
                ForEach(PanelPosition.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Text("点击菜单栏图标和按快捷键都会在这里打开面板。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button("恢复默认大小和位置") {
                model.prefs.panelHeight = nil
                model.prefs.panelWidth = nil
                model.prefs.panelPosition = nil
            }
        }
    }
}
