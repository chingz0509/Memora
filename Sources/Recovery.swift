import Foundation
import CommonCrypto
import CryptoKit

struct UndoBatch {
    let clips: [Clip]
    let order: [UUID]
    let deadline: Date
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
    static let maxSize = 320 * 1024 * 1024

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
            guard value.clips.count <= 500, groups.count == value.groups.count,
                  Set(value.clips.map(\.id)).count == value.clips.count,
                  value.groups.allSatisfy({ (1...30).contains($0.name.count) }),
                  value.clips.allSatisfy({ item in
                      (item.groupIDs ?? []).isSubset(of: groups) &&
                      (item.memo?.count ?? 0) <= 200 && item.files.count <= 100 &&
                      item.files.allSatisfy { $0.isFileURL } &&
                      (item.kind == .files) == !item.files.isEmpty &&
                      (item.kind == .picture) == (item.image != nil) &&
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
        undoBatch = UndoBatch(clips: items, order: history.clips.map(\.id), deadline: Date().addingTimeInterval(30))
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
    }

    func undoDeletion() {
        guard let batch = undoBatch, batch.deadline > Date() else { discardUndo(); return }
        do {
            try mergeLibrary(LibrarySnapshot(clips: batch.clips, groups: groups), undoOrder: batch.order)
            note = "已撤销删除"
        } catch { note = error.localizedDescription }
    }

    func exportSnapshot(onlyStars: Bool) -> LibrarySnapshot {
        LibrarySnapshot(clips: onlyStars ? history.clips.filter(\.star) : history.clips, groups: groups)
    }

    // Merge by group name and content. No live entry can be evicted to make room.
    func mergeLibrary(_ snapshot: LibrarySnapshot, undoOrder: [UUID]? = nil) throws {
        guard !demo, !locked else { throw RecoveryError.unavailable }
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
        let now = Date()
        for var clip in snapshot.clips {
            let memberships = Set((clip.groupIDs ?? []).compactMap { mapping[$0] })
            clip.groupIDs = memberships.isEmpty ? nil : memberships
            let key = clip.identity
            if let i = positions[key] {
                var current = items[i]
                if clip.star && !current.star {
                    current.star = true
                    current.favoriteAt = clip.favoriteAt
                    current.favoriteRank = clip.favoriteRank
                }
                current.pinnedAt = current.pinnedAt ?? clip.pinnedAt
                current.memo = current.memo ?? clip.memo
                current.work = current.work || clip.work
                if !memberships.isEmpty { current.groupIDs = (current.groupIDs ?? []).union(memberships) }
                if current.protected { current.unprotectedAt = nil }
                items[i] = current
            } else {
                if !clip.protected { clip.unprotectedAt = now }
                positions[key] = items.count
                items.append(clip)
            }
        }
        if let undoOrder {
            let ranks = Dictionary(uniqueKeysWithValues: undoOrder.enumerated().map { ($1, $0) })
            items.sort { (ranks[$0.id] ?? -1) < (ranks[$1.id] ?? -1) }
        } else {
            items.sort { $0.time > $1.time }
        }
        var updated = prefs.emptyHistory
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
        recognizeNextImage()
    }
}
