import SwiftUI
import Carbon.HIToolbox

struct RecordedKey: Codable, Equatable {
    var code: Int
    var mask: Int
    var label: String
    var tuple: (String, Int, Int) { (label, code, mask) }

    static func make(code: Int, flags: NSEvent.ModifierFlags, character: String? = nil) -> RecordedKey? {
        let names = [0:"A",1:"S",2:"D",3:"F",4:"H",5:"G",6:"Z",7:"X",8:"C",9:"V",11:"B",12:"Q",13:"W",
                     14:"E",15:"R",16:"Y",17:"T",18:"1",19:"2",20:"3",21:"4",22:"6",23:"5",24:"=",25:"9",
                     26:"7",27:"-",28:"8",29:"0",30:"]",31:"O",32:"U",33:"[",34:"I",35:"P",36:"↩",37:"L",
                     38:"J",39:"'",40:"K",41:";",42:"\\",43:",",44:"/",45:"N",46:"M",47:".",48:"⇥",49:"空格",
                     50:"\u{60}",96:"F5",97:"F6",98:"F7",99:"F3",100:"F8",101:"F9",103:"F11",109:"F10",
                     111:"F12",118:"F4",120:"F2",122:"F1",123:"←",124:"→",125:"↓",126:"↑"]
        let typed = character.flatMap { $0.count == 1 && $0.first?.isLetter == true ? $0.uppercased() : nil }
        guard let name = typed ?? names[code], !flags.intersection([.control,.option,.command]).isEmpty else { return nil }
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

enum ShortcutAction: String, CaseIterable, Identifiable {
    case panel = "打开剪贴板历史"
    case screenshot = "区域截图"

    var id: Self { self }

    var defaultKey: RecordedKey {
        switch self {
        case .panel: return RecordedKey(code: kVK_ANSI_V, mask: shiftKey | cmdKey, label: "⇧⌘V")
        case .screenshot: return RecordedKey(code: kVK_ANSI_A, mask: optionKey | cmdKey, label: "⌥⌘A")
        }
    }

    var other: Self { self == .panel ? .screenshot : .panel }
}

@MainActor extension Controller {
    func captureCombination(_ event: NSEvent, for action: ShortcutAction) {
        guard !event.isARepeat else { return }
        if event.keyCode == kVK_Escape {
            recordingKey = nil
            return
        }
        guard let key = RecordedKey.make(code: Int(event.keyCode), flags: event.modifierFlags,
                                         character: event.charactersIgnoringModifiers) else {
            keyHint = "请同时按住 ⌘、⌥ 或 ⌃。"
            return
        }
        setCombination(key, for: action)
    }

    func setCombination(_ key: RecordedKey?, for action: ShortcutAction) {
        recordingKey = nil
        let desired = key ?? action.defaultKey
        let other = prefs.key(for: action.other)
        guard (desired.code, desired.mask) != (other.code, other.mask),
              (desired.code, desired.mask) != Self.nextKey else {
            keyHint = "这个快捷键已被使用。"
            return
        }
        let previous = prefs
        prefs.setKey(key, for: action)
        keyHint = ""
        #if !PREVIEW
        switch action {
        case .panel: installKey()
        case .screenshot: installCaptureKey()
        }
        let installed = action == .panel ? shortcut : captureKeyAvailable
        if !installed {
            prefs = previous
            switch action {
            case .panel: installKey()
            case .screenshot: installCaptureKey()
            }
            keyHint = "无法使用这个快捷键，请试一个别的组合。"
        }
        #endif
    }
}

struct ShortcutControls: View {
    @ObservedObject var model: Controller

    var body: some View {
        ForEach(ShortcutAction.allCases) { action in
            let editing = model.recordingKey == action
            let label = model.prefs.key(for: action).label
            HStack {
                Text(action.rawValue)
                Spacer()
                Button {
                    model.recordingKey = editing ? nil : action
                    model.keyHint = ""
                } label: {
                    Text(editing ? "请按快捷键" : label)
                        .monospaced().frame(minWidth: 88, minHeight: 20)
                }
                .tint(editing ? .accentColor : nil)
                .accessibilityLabel(editing ? "请按快捷键" : "\(action.rawValue)快捷键，\(label)")
                .accessibilityHint(editing ? "按 Esc 取消" : "点击更改")
                .help(editing ? "按 Esc 取消" : "点击更改快捷键")
                .disabled(action == .screenshot && model.demo)
                .contextMenu {
                    if action == .screenshot {
                        Button("关闭快捷键") {
                            model.prefs.customCaptureKey = nil
                            model.prefs.captureShortcut = 3
                            model.installCaptureKey()
                        }
                    }
                    Button("恢复默认") { model.setCombination(nil, for: action) }
                        .disabled(label == action.defaultKey.label)
                }
            }
        }
        if !model.keyHint.isEmpty {
            Text(model.keyHint).foregroundStyle(.orange)
        }
        if !model.shortcutWarning.isEmpty {
            HStack {
                Text(model.shortcutWarning).foregroundStyle(.orange)
                Button("重试", action: model.retryPanelKey)
            }
        }
        if !model.demo && model.prefs.captureKey.2 != 0 && !model.captureKeyAvailable {
            Text("区域截图快捷键不可用。").foregroundStyle(.orange)
        }
    }
}
