import Foundation
import CommonCrypto
import CryptoKit

struct UndoBatch {
    let clips: [Clip]
    let order: [UUID]
    let deadline: Date
    var originalTimes: [UUID: Date] = [:]
    let id = UUID()
}

struct UndoProposal: Identifiable {
    let id: UUID
    let removals: Set<UUID>
}

enum RecoveryError: LocalizedError {
    case invalid, full, write, password, unavailable
    var errorDescription: String? {
        switch self {
        case .invalid: return "密码不正确、备份已损坏或版本不支持。当前记录未改变。"
        case .full: return "合并后超出容量或存在冲突。请检查历史上限，当前记录未改变。"
        case .write: return "无法写入。请检查文件权限、可用空间和钥匙串。"
        case .password: return "请使用至少 10 个字符的备份密码。"
        case .unavailable: return "请先开启记录并解锁存档。"
        }
    }
}

enum PortableBackup {
    // Version 1: fixed KDF parameters, fresh salt and GCM nonce for every export.
    private static let magic = Data("MemoraBackup1\n".utf8)
    static let maxSize = 600 * 1024 * 1024

    private static func derive(_ password: String, salt: Data) throws -> SymmetricKey {
        var out = [UInt8](repeating: 0, count: 32)
        let pass = password.precomposedStringWithCanonicalMapping
        let status = pass.withCString { bytes in
            salt.withUnsafeBytes { buffer in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), bytes, pass.utf8.count,
                    buffer.bindMemory(to: UInt8.self).baseAddress, salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &out, 32)
            }
        }
        guard status == kCCSuccess else { throw RecoveryError.invalid }
        return SymmetricKey(data: out)
    }

    static func encode(_ value: LibrarySnapshot, password: String) throws -> Data {
        guard password.count >= 10 else { throw RecoveryError.password }
        let salt = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
        let header = magic + salt
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let raw = try encoder.encode(value)
        guard raw.count + header.count + 28 <= maxSize else { throw RecoveryError.full }
        let box = try AES.GCM.seal(raw, using: derive(password, salt: salt), authenticating: header)
        guard let bytes = box.combined else { throw RecoveryError.write }
        return header + bytes
    }

    static func decode(_ data: Data, password: String) throws -> LibrarySnapshot {
        let offset = magic.count + 16
        guard data.count > offset + 28, data.count <= maxSize, data.starts(with: magic) else {
            throw RecoveryError.invalid
        }
        do {
            let header = data.prefix(offset)
            let key = try derive(password, salt: Data(header.suffix(16)))
            let raw = try AES.GCM.open(AES.GCM.SealedBox(combined: data.dropFirst(offset)), using: key, authenticating: header)
            let value = try PropertyListDecoder().decode(LibrarySnapshot.self, from: raw)
            let groups = Set(value.groups.map(\.id))
            guard value.clips.count <= 500 + History.favoriteLimit, groups.count == value.groups.count,
                  Set(value.clips.map(\.id)).count == value.clips.count,
                  value.groups.allSatisfy({ (1...30).contains($0.name.count) }),
                  value.clips.allSatisfy({ item in
                      (item.groupIDs ?? []).isSubset(of: groups) &&
                      (item.memo?.count ?? 0) <= 200 && item.files.count <= 100 &&
                      item.files.allSatisfy { $0.isFileURL } &&
                      (item.kind == .files) == !item.files.isEmpty &&
                      (item.kind == .picture) == (item.image != nil) &&
                      (item.siteIcon?.count ?? 0) <= 131072 &&
                      (item.companionImage == nil || (item.image == nil && item.files.isEmpty)) &&
                      (item.imageFirst == nil || item.companionImage != nil) &&
                      (item.companionImage?.count ?? 0) <= 16 * 1024 * 1024 &&
                      (item.image?.count ?? 0) <= 16 * 1024 * 1024 &&
                      (item.rtf?.count ?? 0) + (item.html?.count ?? 0) <= 2 * 1024 * 1024
                  }) else { throw RecoveryError.invalid }
            return value
        } catch { throw RecoveryError.invalid }
    }

    static func read(_ url: URL, password: String) throws -> LibrarySnapshot {
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard info.isRegularFile == true, let size = info.fileSize, size <= maxSize else { throw RecoveryError.invalid }
        return try decode(Data(contentsOf: url), password: password)
    }
}

@MainActor extension Controller {
    func rememberDeletion(_ ids: Set<UUID>) {
        guard !demo, !locked else { return }
        discardUndo()
        let items = history.clips.filter { ids.contains($0.id) }
        guard !items.isEmpty else { return }
        undoBatch = UndoBatch(clips: items, order: history.clips.map(\.id), deadline: Date().addingTimeInterval(30),
                              originalTimes: Dictionary(uniqueKeysWithValues: history.clips.map { ($0.id, $0.time) }))
        let timer = Timer(timeInterval: 30, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.discardUndo() }
        }
        RunLoop.main.add(timer, forMode: .common)
        undoTimer = timer
    }

    func discardUndo() {
        undoTimer?.invalidate()
        undoTimer = nil
        undoBatch = nil
        undoProposal = nil
    }

    func undoDeletion() { restoreDeletion(approved: nil) }

    func confirmUndo(_ proposal: UndoProposal) {
        guard undoBatch?.id == proposal.id else { return }
        undoProposal = nil
        restoreDeletion(approved: proposal.removals)
    }

    private func restoreDeletion(approved: Set<UUID>?) {
        guard let batch = undoBatch else { return }
        guard batch.deadline > Date() else {
            discardUndo()
            note = "撤销时间已过"
            return
        }
        do {
            try mergeLibrary(LibrarySnapshot(clips: batch.clips, groups: groups), undo: batch, approved: approved)
        } catch RecoveryError.full {
            note = "没有足够的旧记录可腾出空间，请提高容量上限后重试"
        } catch { note = error.localizedDescription }
    }

    // Insert only missing records. A new copy may have moved an existing ID to the front.
    private func insertDeleted(_ deleted: [Clip], into items: inout [Clip], batch: UndoBatch) {
        let ranks = Dictionary(uniqueKeysWithValues: batch.order.enumerated().map { ($1, $0) })
        for clip in deleted {
            let position = items.firstIndex {
                batch.originalTimes[$0.id] == $0.time && (ranks[$0.id] ?? -1) > (ranks[clip.id] ?? -1)
            }
            items.insert(clip, at: position ?? items.endIndex)
        }
    }

    private func makeUndoRoom(_ items: inout [Clip], batch: UndoBatch, approved: Set<UUID>?) throws -> Bool {
        let restored = Set(batch.clips.map(\.id))
        let regular = items.filter { !$0.star }
        var bytes = regular.reduce(0) { $0 + $1.size }
        var removals = Set<UUID>()
        func fits() -> Bool { regular.count - removals.count <= prefs.limit && bytes <= prefs.budget }
        for clip in History.evictionOrder(items, promoteUsed: prefs.promoteUsed == true) {
            if fits() { break }
            guard !restored.contains(clip.id), batch.originalTimes[clip.id] == clip.time else { continue }
            removals.insert(clip.id)
            bytes -= clip.size
        }
        guard fits() else { throw RecoveryError.full }
        guard !removals.isEmpty else { return true }
        // Recompute after confirmation. Never substitute a different victim silently.
        guard approved == removals else {
            undoProposal = UndoProposal(id: batch.id, removals: removals)
            return false
        }
        items.removeAll { removals.contains($0.id) }
        return true
    }

    func exportSnapshot(onlyStars: Bool) -> LibrarySnapshot {
        LibrarySnapshot(clips: history.clips.filter { !$0.expired && (!onlyStars || $0.star) }, groups: groups)
    }

    // A backup never evicts a live entry. Only undo can request explicit cleanup.
    func mergeLibrary(_ snapshot: LibrarySnapshot, undo: UndoBatch? = nil, approved: Set<UUID>? = nil) throws {
        guard !demo, !locked, !interfaceLocked else { throw RecoveryError.unavailable }
        var names = groups
        var mapping: [UUID:UUID] = [:]
        for group in snapshot.groups {
            if let existing = names.first(where: { $0.name.localizedCaseInsensitiveCompare(group.name) == .orderedSame }) {
                mapping[group.id] = existing.id
            } else {
                guard validName(group.name) == group.name else { throw RecoveryError.invalid }
                let newGroup = names.contains(where: { $0.id == group.id }) ? ClipGroup(name: group.name) : group
                names.append(newGroup)
                mapping[group.id] = newGroup.id
            }
        }
        var items = history.clips
        var positions: [Data:Int] = [:]
        for (i, item) in items.enumerated() { positions[item.identity] = i }
        let existing = Dictionary(uniqueKeysWithValues: items.enumerated().map { ($1.id, $0) })
        let liveCount = items.count
        let now = Date()
        let eligible = snapshot.clips.filter { ($0.expiresAt ?? .distantFuture) > now }
        if undo != nil && eligible.isEmpty {
            discardUndo()
            note = "记录已到期，无法恢复"
            return
        }
        let addedGroups = names.count - groups.count
        var imported = Set<UUID>()
        var merged = 0
        var restoredExpiry = false
        for var clip in eligible {
            let memberships = Set((clip.groupIDs ?? []).compactMap { mapping[$0] })
            clip.groupIDs = memberships.isEmpty ? nil : memberships
            let key = clip.identity
            // Relocation changes the path hash but preserves the logical file card.
            let local = existing[clip.id]
            let relocated = local.flatMap { clip.kind == .files && items[$0].kind == .files ? $0 : nil }
            if let i = relocated ?? positions[key] {
                var current = items[i]
                imported.insert(current.id)
                merged += 1
                // Merging copies must not extend either explicit deletion deadline.
                if let expiry = clip.expiresAt, expiry < (current.expiresAt ?? .distantFuture) {
                    current.expiresAt = expiry
                    restoredExpiry = true
                }
                if clip.star && !current.star {
                    current.star = true
                    current.favoriteAt = clip.favoriteAt
                    current.favoriteRank = clip.favoriteRank
                }
                current.pinnedAt = current.pinnedAt ?? clip.pinnedAt
                current.memo = current.memo ?? clip.memo
                current.title = current.title ?? clip.title
                current.siteIcon = current.siteIcon ?? clip.siteIcon
                current.work = current.work || clip.work
                if !memberships.isEmpty { current.groupIDs = (current.groupIDs ?? []).union(memberships) }
                if current.protected { current.unprotectedAt = nil }
                items[i] = current
            } else {
                if local != nil { clip = clip.withFreshID() }
                if undo == nil && !clip.protected { clip.unprotectedAt = now }
                imported.insert(clip.id)
                positions[key] = items.count
                items.append(clip)
            }
        }
        if let undo {
            let missing = Array(items.dropFirst(liveCount))
            items.removeLast(missing.count)
            insertDeleted(missing, into: &items, batch: undo)
            guard try makeUndoRoom(&items, batch: undo, approved: approved) else { return }
        } else {
            items.sort { $0.time > $1.time }
        }
        var updated = history
        updated.limit = prefs.limit
        updated.budget = prefs.budget
        guard updated.replaceExactly(items) else { throw RecoveryError.full }
        if prefs.storage != .session {
            let saved = prefs.storage == .favorites ? items.filter(\.star) : items
            do { try writer.replace(with: LibrarySnapshot(clips: saved, groups: names)) }
            catch { throw RecoveryError.write }
            saveFailed = false
            storageMessage = ""
        }
        let previous = selected?.id
        groups = names
        history = updated
        discardUndo()
        capacityWarning = ""
        refreshResults(keeping: previous)
        if let undo {
            var result: [String] = []
            if eligible.count > merged { result.append("已恢复 \(eligible.count - merged) 条") }
            if merged > 0 { result.append("合并 \(merged) 条重复记录") }
            if restoredExpiry { result.append("沿用较早到期时间") }
            let expired = undo.clips.count - eligible.count
            if expired > 0 { result.append("\(expired) 条已到期") }
            note = result.joined(separator: "，")
        } else {
            let saved = items.filter { imported.contains($0.id) && (prefs.storage == .all || (prefs.storage == .favorites && $0.star)) }.count
            recoverySummary = "新增 \(eligible.count - merged) 条，合并 \(merged) 条，跳过已到期 \(snapshot.clips.count - eligible.count) 条，新增 \(addedGroups) 个分组。按当前设置保存 \(saved) 条，仅本次可用 \(imported.count - saved) 条。"
        }
        recognizeNextImage()
    }
}
