import SwiftUI
import Carbon.HIToolbox

// Only linked into the --isolated driver. Ordinary windows in an inactive
// accessory process never request the WindowServer keyboard focus that a
// nonactivating panel normally takes from the frontmost application.
final class IsolatedShelfHost: NSHostingView<AnyView> {
    convenience init(rootView: Shelf) {
        if #available(macOS 15, *) {
            // SwiftUI scroll views install their own hit-test containers.
            self.init(rootView: AnyView(rootView.allowsWindowActivationEvents(true)))
        } else {
            self.init(rootView: AnyView(rootView))
        }
    }

    // In an inactive window AppKit would consume the first non-command click
    // for activation before SwiftUI gets to evaluate the gesture.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class IsolatedApplication: NSApplication {
    // NSAlert requests activation even for a sheet on an inactive parent.
    override func activate(ignoringOtherApps flag: Bool) {}
    @available(macOS 14, *) override func activate() {}
}

@MainActor enum IsolatedWindows {
    static let panelKey = ("isolated", kVK_F19, controlKey | optionKey | shiftKey | cmdKey)

    static func configure(_ app: NSApplication) {
        precondition(app is IsolatedApplication)
        _ = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: app, queue: .main) { _ in
            print("Unexpected activation of isolated test")
            exit(1)
        }
    }

    static func monitor(_ route: @escaping (NSEvent) -> NSEvent?) -> Any? {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let passed = route(event) else { return nil }
            // The inactive process has no system key window for unhandled text.
            guard let panel = passed.window as? Tray, acceptsInput(panel),
                  let editor = panel.firstResponder as? NSTextView else { return passed }
            editor.interpretKeyEvents([passed])
            return nil
        }
    }

    static func prepare(_ window: NSWindow) {
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.animationBehavior = .none
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
    }

    static func show(_ window: NSWindow) {
        prepare(window)
        window.orderBack(nil)
    }

    static func acceptsInput(_ window: NSWindow) -> Bool {
        guard !NSApp.isActive, !window.isKeyWindow, window.isVisible,
              window.alphaValue == 0, window.ignoresMouseEvents,
              window.attachedSheet == nil, let responder = window.firstResponder else { return false }
        return responder === window || (responder as? NSView)?.window === window
    }
}
