import SwiftUI

@MainActor extension Controller {
    var shouldRevealAtLaunch: Bool {
        demo || locked || prefs.silentLaunch != true
    }

    var pauseHint: String? {
        prefs.pauseUntil.map { "暂停至 " + $0.formatted(date: .omitted, time: .shortened) }
    }

    func restoreRecording() {
        guard !demo, !locked else { return }
        guard prefs.resume else {
            cancelResume()
            return
        }
        if let deadline = prefs.pauseUntil, deadline > Date() {
            scheduleResume(at: deadline)
            refreshStatus()
        } else {
            cancelResume()
            setRecording(true)
        }
    }

    func pause(until deadline: Date) {
        guard !demo, !locked, recording, deadline > Date() else { return }
        prefs.pauseUntil = deadline
        setRecording(false)
        scheduleResume(at: deadline)
        note = pauseHint ?? ""
    }

    private func scheduleResume(at deadline: Date) {
        resumeTimer?.invalidate()
        let timer = Timer(fire: deadline, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.prefs.pauseUntil == deadline, !self.recording else { return }
                if Date() < deadline { self.scheduleResume(at: deadline); return }
                self.cancelResume()
                guard !self.locked, !self.demo else { return }
                self.setRecording(true)
                self.feedback.display("定时暂停结束，已继续记录")
            }
        }
        resumeTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func cancelResume() {
        resumeTimer?.invalidate()
        resumeTimer = nil
        if prefs.pauseUntil != nil { prefs.pauseUntil = nil }
    }

    func remainPaused() {
        guard prefs.pauseUntil != nil else { return }
        cancelResume()
        prefs.resume = false
        note = "已取消定时恢复，下次启动不会自动记录"
        refreshStatus()
    }
}

struct PauseOptions: View {
    @ObservedObject var model: Controller

    var body: some View {
        if model.recording {
            ForEach([5, 30, 60], id: \.self) { minutes in
                Button(minutes == 60 ? "暂停 1 小时" : "暂停 \(minutes) 分钟") {
                    model.pause(until: Date().addingTimeInterval(Double(minutes) * 60))
                }
            }
        } else if let hint = model.pauseHint {
            Text(hint)
            Button("取消定时恢复，保持暂停", action: model.remainPaused)
        }
    }
}
