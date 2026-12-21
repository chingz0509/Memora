import SwiftUI

@MainActor final class RegionCapture {
    enum Result { case copied, cancelled, permissionRequired, failed }

    var active = false
    private var process: Process?

    func cancel() {
        if let process, process.isRunning { process.terminate() }
    }

    func run() async -> Result {
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            return .permissionRequired
        }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        // Interactive rectangle only, directly to the clipboard, without a file.
        task.arguments = ["-i", "-s", "-c", "-x"]
        task.standardError = FileHandle.nullDevice
        process = task
        defer { process = nil }
        return await withCheckedContinuation { completion in
            task.terminationHandler = { finished in
                // Esc exits the system selector with a nonzero status.
                switch finished.terminationStatus {
                case 0: completion.resume(returning: .copied)
                case 1: completion.resume(returning: .cancelled)
                default: completion.resume(returning: .failed)
                }
            }
            do { try task.run() }
            catch {
                task.terminationHandler = nil
                completion.resume(returning: .failed)
            }
        }
    }
}

@MainActor final class ActionFeedback {
    private var toast: NSPanel?
    private(set) var message: String?
    func hideMessage() {
        message = nil
        toast?.orderOut(nil)
        toast = nil
    }

    func display(_ message: String, success: Bool = true) {
        hideMessage()
        #if PREVIEW || ISOLATED_TESTS
        // Automated checks inspect the message without presenting a desktop overlay.
        self.message = message
        #else
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main else { return }
        let content = NSHostingView(rootView:
            Label(message, systemImage: success ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .medium))
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(.regularMaterial, in: Capsule()))
        let size = content.fittingSize
        let rect = NSRect(x: screen.visibleFrame.midX - size.width / 2, y: screen.visibleFrame.minY + 44,
                          width: size.width, height: size.height)
        let window = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.ignoresMouseEvents = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        window.contentView = content
        window.orderFrontRegardless()
        toast = window
        self.message = message
        DispatchQueue.main.asyncAfter(deadline: .now() + (success ? 1.5 : 3)) { [weak self, weak window] in
            if self?.toast === window { self?.hideMessage() }
        }
        #endif
    }
}

@MainActor extension Controller {
    var captureHint: String {
        let shortcut = captureKeyAvailable ? "  " + prefs.captureKey.0 : ""
        return "区域截图" + shortcut + (recording ? " · 拖动框选，Esc 取消" : " · 暂停期间仅复制")
    }

    func canRecordScreenshot(from bundle: String) -> Bool {
        recording && !demo && !locked && prefs.records(.picture) && prefs.excluded[bundle] == nil && Clipboard.allowed(types: [], app: bundle)
    }

    func captureRegion() {
        beginRegionCapture { [screenshot] in await screenshot.run() }
    }

    func beginRegionCapture(using select: @escaping @MainActor () async -> RegionCapture.Result) {
        guard !demo, !screenshot.active, panel.attachedSheet == nil, !needsCapturePermission else { return }
        poll()
        let source = targetApp?.bundleIdentifier ?? ""
        let recordAtStart = canRecordScreenshot(from: source)
        let wasVisible = panel.isVisible
        screenshot.active = true
        feedback.hideMessage()
        if wasVisible { dismiss() }
        let previous = pasteboard.changeCount
        Task { @MainActor in
            // Let the panel, menu and any previous toast leave the screen.
            try? await Task.sleep(for: .milliseconds(120))
            let result = await select()
            screenshot.active = false
            switch result {
            case .permissionRequired:
                show()
                needsCapturePermission = true
            case .failed:
                feedback.display("无法启动系统截图工具", success: false)
            case .cancelled:
                if wasVisible { show() }
            case .copied:
                let current = targetApp?.bundleIdentifier ?? ""
                if let message = finishScreenshot(after: previous, allowed: recordAtStart &&
                    canRecordScreenshot(from: source) && canRecordScreenshot(from: current)) {
                    feedback.display(message)
                } else if wasVisible {
                    show()
                }
            }
        }
    }

    // The system helper writes the image. Consume that pasteboard revision once,
    // including when the user paused recording or excluded the source app.
    func finishScreenshot(after previous: Int, allowed: Bool) -> String? {
        let count = pasteboard.changeCount
        guard count != previous else { return nil }
        lastChange = count
        scheduleAutoClear(count)
        guard allowed, recording, !demo else { return "截图已复制 · 未记录" }
        if consumeSkip() { return "截图已复制 · 已跳过记录" }
        guard let clip = Clipboard.read(pasteboard, app: "", name: "区域截图"), clip.kind == .picture,
              pasteboard.changeCount == count else { return "截图已复制 · 未加入历史" }
        return insertClip(clip) ? "截图已复制 · 已加入历史" : "截图已复制 · 历史空间已满"
    }
}
