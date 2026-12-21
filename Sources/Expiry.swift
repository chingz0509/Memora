import SwiftUI

struct ExpirySheet: View {
    @ObservedObject var model: Controller
    let clip: Clip
    private typealias Deadline = State<Date>
    @Deadline private var date = Date().addingTimeInterval(3600)

    private func save(_ value: Date?) {
        guard model.expiryTarget?.id == clip.id else { return }
        model.expiryTarget = nil
        model.setExpiry(clip, date: value)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("到期自动删除").font(.headline)
            DatePicker("删除时间", selection: $date, in: Date()..., displayedComponents: [.date, .hourAndMinute])
            Text("到期会删除该条记录，即使已收藏、置顶或分组。不能撤销。原文件、系统剪贴板和已导出的备份不受影响。")
                .fixedSize(horizontal: false, vertical: true)
            Text("普通记录仍可能因容量或保存范围提前清理。").font(.callout).foregroundStyle(.secondary)
            HStack {
                if clip.expiresAt != nil { Button("取消到期") { save(nil) } }
                Spacer()
                Button("返回") { model.expiryTarget = nil }.keyboardShortcut(.cancelAction)
                Button("确认设置", role: .destructive) { save(date) }.disabled(date <= Date())
            }
        }.padding(22).frame(width: 396).onAppear {
            if let expiry = clip.expiresAt, expiry > Date() { date = expiry }
        }
    }
}

@MainActor extension Controller {
    func updateExpiryTimer() {
        let next = [history.clips.compactMap(\.expiresAt).min(), draftContext?.expiry].compactMap { $0 }.min()
        guard next != deadlineTimer?.fireDate else { return }
        deadlineTimer?.invalidate()
        deadlineTimer = nil
        guard let next else { return }
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.deadlineTimer = nil
                self?.pruneHistory()
            }
        }
        deadlineTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func setExpiry(_ item: Clip, date: Date?) {
        guard !demo, !locked,
              let i = history.clips.firstIndex(where: { $0.id == item.id && $0.time == item.time }),
              !history.clips[i].expired, date.map({ $0 > Date() }) ?? true else {
            note = "记录或时间已变化，请重试"
            return
        }
        history.clips[i].expiresAt = date
        if let context = draftContext, context.ids.contains(item.id) {
            let sources = history.clips.filter { context.ids.contains($0.id) }
            var deadlines = sources.compactMap(\.expiresAt)
            if sources.count < context.ids.count, let prior = context.expiry { deadlines.append(prior) }
            draftContext?.expiry = deadlines.min()
            updateExpiryTimer()
        }
        persistHistory()
        note = date.map { "到期删除 · " + $0.formatted(date: .abbreviated, time: .shortened) } ?? "已取消到期"
    }
}
