import Foundation

struct HistoryLimits: Equatable {
    let count: Int
    let capacityMiB: Int
    let days: Int

    var budget: Int { capacityMiB * 1_048_576 }

    init(count: Int, capacityMiB: Int, days: Int) {
        self.count = count
        self.capacityMiB = capacityMiB
        self.days = days
    }

    init(_ prefs: Preferences) {
        self.init(count: prefs.limit, capacityMiB: prefs.capacityMiB ?? 64, days: prefs.days)
    }
}

struct HistoryCleanupPlan {
    struct LimitChange {
        let from: HistoryLimits
        let to: HistoryLimits
        let review: LibraryReview
    }

    let records: [LibraryReview.Record]
    let limitChange: LimitChange?
    var bytes: Int { records.reduce(0) { $0 + $1.size } }
}

@MainActor extension Controller {
    func planCleanup(_ clips: [Clip]) -> HistoryCleanupPlan {
        HistoryCleanupPlan(records: clips.filter { !$0.protected }.map(LibraryReview.Record.init), limitChange: nil)
    }

    func planLimits(_ limits: HistoryLimits) -> HistoryCleanupPlan? {
        guard !interfaceLocked, !locked, [50, 100, 200, 500].contains(limits.count),
              [32, 64, 128, 256].contains(limits.capacityMiB), (0...3650).contains(limits.days) else { return nil }
        poll()
        let from = HistoryLimits(prefs)
        let protectedCount = history.clips.filter { $0.protected && !$0.star }.count
        guard limits.count >= protectedCount || limits.count >= from.count,
              history.protectedBytes <= limits.budget || limits.budget >= from.budget else {
            capacityWarning = "未收藏的置顶与分组记录已超过所选上限，请先整理这些记录。"
            return nil
        }
        return HistoryCleanupPlan(records: removals(for: limits),
                                  limitChange: .init(from: from, to: limits, review: reviewLibrary()))
    }

    func applyCleanup(_ plan: HistoryCleanupPlan) {
        guard !interfaceLocked, !locked else { return }
        poll()
        if let change = plan.limitChange {
            guard HistoryLimits(prefs) == change.from, reviewLibrary() == change.review,
                  removals(for: change.to) == plan.records else {
                capacityWarning = "历史或设置已变化，请重新选择上限"
                return
            }
            validateDraft()
            var changed = prefs
            changed.limit = change.to.count
            changed.capacityMiB = change.to.capacityMiB
            changed.days = change.to.days
            prefs = changed
            if !demo {
                history.limit = change.to.count
                history.budget = change.to.budget
            }
            removeReviewedRecords(Set(plan.records.map(\.id)), keeping: panel?.isVisible == true ? selected?.id : nil)
        } else if !demo {
            let approved = Dictionary(uniqueKeysWithValues: plan.records.map { ($0.id, $0) })
            let remaining = history.clips.filter {
                guard !$0.protected, let record = approved[$0.id] else { return false }
                return record == LibraryReview.Record($0)
            }
            removeReviewedRecords(Set(remaining.map(\.id)), keeping: nil)
            if remaining.count < plan.records.count { capacityWarning = "已跳过期间发生变化或受保护的记录" }
        }
    }

    private func removals(for limits: HistoryLimits) -> [LibraryReview.Record] {
        guard !demo else { return [] }
        var projected = history
        projected.limit = limits.count
        projected.budget = limits.budget
        let ids = projected.pruningIDs(days: prefs.storage == .all ? limits.days : 0,
                                       promoteUsed: prefs.promoteUsed == true)
        return history.clips.filter { ids.contains($0.id) }.map(LibraryReview.Record.init)
    }

    private func removeReviewedRecords(_ ids: Set<UUID>, keeping selection: UUID?) {
        capacityWarning = ""
        guard !ids.isEmpty else { return }
        history.removeAll(in: ids)
        finishHistoryRemoval(keeping: selection)
    }
}
