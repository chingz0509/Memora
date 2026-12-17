import Foundation

enum MergeSeparator: String, CaseIterable {
    case line = "换行", paragraph = "空行", space = "空格", comma = "逗号", none = "无分隔"
    var text: String {
        switch self {
        case .line: return "\n"
        case .paragraph: return "\n\n"
        case .space: return " "
        case .comma: return ", "
        case .none: return ""
        }
    }
}

enum MergeOrder: String, CaseIterable {
    case selection = "点选顺序", display = "列表顺序", reverse = "列表倒序"
}

@MainActor extension Controller {
    func orderedIDs(in items: [Clip]) -> [UUID] {
        switch mergeOrder {
        case .selection: return selectionOrder
        case .display: return items.filter { markedIDs.contains($0.id) }.map(\.id)
        case .reverse: return items.reversed().filter { markedIDs.contains($0.id) }.map(\.id)
        }
    }

    func mergedText() -> String? {
        guard !demo, selecting, markedIDs.count >= 2 else { return nil }
        let items = visible.filter { markedIDs.contains($0.id) }
        guard items.count == markedIDs.count else { return nil }
        var parts: [UUID: String] = [:]
        for item in items {
            if item.kind == .files && !item.files.isEmpty {
                parts[item.id] = item.files.map(\.path).joined(separator: "\n")
            } else if let text = item.editableText {
                parts[item.id] = text
            } else { return nil }
        }
        let ids = orderedIDs(in: items)
        guard ids.count == items.count, Set(ids) == markedIDs else { return nil }
        return ids.compactMap { parts[$0] }.joined(separator: mergeSeparator.text)
    }

    func mergeCopy(edit: Bool = false) {
        guard !demo else { return }
        guard let text = mergedText() else {
            note = markedIDs.count < 2 ? "请至少选择两条记录" : "有图片尚未识别出文字，请移除后再合并"
            return
        }
        if edit { note = ""; beginDraft(text, sources: visible.filter { markedIDs.contains($0.id) }) }
        else { choose(.plain(text, from: "Memora"), copyOnly: true) }
    }

    var activeGroup: ClipGroup? {
        guard case let .group(id) = tab else { return nil }
        return groups.first { $0.id == id }
    }

    func validName(_ input: String, except id: UUID? = nil) -> String? {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let others = groups.filter { $0.id != id }.map(\.name) + ["历史", "收藏", "工作"]
        guard !name.isEmpty, name.count <= 30, name.rangeOfCharacter(from: .controlCharacters) == nil,
              !others.contains(where: { $0.localizedCaseInsensitiveCompare(name) == .orderedSame }) else { return nil }
        return name
    }

    func promptForGroup(_ ids: Set<UUID> = []) {
        guard !demo, !locked else { return }
        groupName = ""
        pendingGroupMembers = ids
        newGroupPrompt = true
    }

    @discardableResult
    func createGroup(_ input: String, members: Set<UUID> = []) -> ClipGroup? {
        guard !demo, !locked, let name = validName(input) else { return nil }
        let group = ClipGroup(name: name)
        groups.append(group)
        if !members.isEmpty { setMembers(members, group: group.id, included: true) }
        else { persistHistory() }
        return group
    }

    func renameGroup(_ id: UUID, to input: String) {
        guard !demo, !locked, let name = validName(input, except: id),
              let i = groups.firstIndex(where: { $0.id == id }) else { return }
        let previous = selected?.id
        groups[i].name = name
        refreshResults(keeping: previous)
        persistHistory()
    }

    func moveGroup(_ id: UUID, by offset: Int) {
        guard !demo, !locked, let i = groups.firstIndex(where: { $0.id == id }),
              groups.indices.contains(i + offset) else { return }
        groups.swapAt(i, i + offset)
        persistHistory()
    }

    func removeGroup(_ id: UUID) {
        guard !demo, !locked, groups.contains(where: { $0.id == id }) else { return }
        let previous = selected?.id
        let members = history.clips.filter { $0.groupIDs?.contains(id) == true }
        guard updateMembership(Set(members.map(\.id)), group: id, included: false) else { return }
        groups.removeAll { $0.id == id }
        if tab == .group(id) { tab = .history }
        refreshResults(keeping: previous)
        persistHistory()
    }

    // Update a copy so removing multiple records from their last group is all-or-nothing.
    private func updateMembership(_ ids: Set<UUID>, group: UUID, included: Bool) -> Bool {
        var clips = history.clips
        for i in clips.indices where ids.contains(clips[i].id) {
            var memberships = clips[i].groupIDs ?? []
            guard memberships.contains(group) != included else { continue }
            if included { memberships.insert(group) } else { memberships.remove(group) }
            clips[i].groupIDs = memberships.isEmpty ? nil : memberships
            if !clips[i].protected && (history.regularCount > history.limit || history.used > history.budget) {
                capacityWarning = "移出后记录会被立即清理，请先提高上限。"
                return false
            }
            clips[i].unprotectedAt = clips[i].protected ? nil : Date()
        }
        history.clips = clips
        capacityWarning = ""
        return true
    }

    func setMembers(_ ids: Set<UUID>, group: UUID, included: Bool) {
        let previous = selected?.id
        guard !demo, !locked, let target = groups.first(where: { $0.id == group }),
              updateMembership(ids, group: group, included: included) else { return }
        refreshResults(keeping: previous)
        note = (included ? "已加入「" : "已移出「") + target.name + "」"
        persistHistory()
    }

    func showGroupSettings() {
        settingsPage = 4
        openSettings()
    }

    func cleanRegular(_ ids: Set<UUID>) {
        guard !demo, !locked else { return }
        let removable = Set(history.clips.filter { !$0.protected && ids.contains($0.id) }.map(\.id))
        guard !removable.isEmpty else { return }
        history.removeAll(in: removable)
        capacityWarning = ""
        closePreview()
        reconcileSelection()
        index = min(index, max(0, visible.count - 1))
        persistHistory()
    }

    func changeLimits(count: Int, mb: Int, days: Int) {
        guard !locked, [50,100,200,500].contains(count), [32,64,128,256].contains(mb), (0...3650).contains(days) else { return }
        let protected = history.clips.filter { $0.protected && !$0.star }.count
        guard count >= protected || count >= prefs.limit,
              history.protectedBytes <= mb * 1024 * 1024 || mb >= (prefs.capacityMiB ?? 64) else {
            capacityWarning = "未收藏的置顶与分组记录已超过所选上限，请先整理这些记录。"
            return
        }
        var changed = prefs
        changed.limit = count
        changed.capacityMiB = mb
        changed.days = days
        prefs = changed
        capacityWarning = ""
        pruneHistory()
    }
}
