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
        guard prefs.recordsAtLaunch else {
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
        prefs.manuallyPaused = true
        note = "已暂停记录，直到你手动继续"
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
            Button("自定义时长…") {
                model.settingsPage = 2
                model.openSettings()
            }
        } else if let hint = model.pauseHint {
            Text(hint)
            Button("取消定时恢复，保持暂停", action: model.remainPaused)
        }
    }
}

@MainActor extension Controller {
    func pauseForMinutes(_ minutes: Int) {
        guard (1...1440).contains(minutes) else { return }
        pause(until: Date().addingTimeInterval(TimeInterval(minutes * 60)))
    }

    func recentRegular(minutes: Int, now: Date = Date()) -> [Clip] {
        let cutoff = now.addingTimeInterval(-TimeInterval(minutes * 60))
        return history.clips.filter { !$0.protected && $0.time >= cutoff && $0.time <= now }
    }
}

struct CustomPause: View {
    @ObservedObject var model: Controller
    private typealias Input = State<String>
    @Input private var minutes = "15"
    var body: some View {
        HStack {
            Text("自定义暂停")
            TextField("1–1440", text: $minutes).frame(width: 70)
            Text("分钟")
            Spacer()
            Button("开始暂停") { model.pauseForMinutes(Int(minutes) ?? 0) }
                .disabled(!(1...1440).contains(Int(minutes) ?? 0))
        }.help("输入 1 至 1440 分钟")
    }
}
