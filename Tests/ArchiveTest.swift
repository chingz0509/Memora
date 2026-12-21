import AppKit
import CryptoKit
import Security

@main struct ArchiveTest {
    @MainActor static func main() throws {
        if CommandLine.arguments.contains("--test-keychain") {
            let id = "local.memora.TEST." + UUID().uuidString
            let key1 = try VaultKey.fetch(create: true, service: id)
            defer {
                let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                             kSecAttrService as String: id,
                                             kSecAttrAccount as String: "history"]
                precondition(SecItemDelete(query as CFDictionary) == errSecSuccess)
                print("Temporary key removed")
            }
            let key2 = try VaultKey.fetch(create: false, service: id)
            precondition(key1 == key2)
            print("Temporary keychain round trip passed")
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let key = SymmetricKey(size: .bits256)
        let url = folder.appendingPathComponent("history.enc")
        let store = Archive(url: url) { _ in key }
        let empty = try store.load()
        precondition(empty.isEmpty)
        try store.erase()
        let marker = "memora-demo-private-592"
        let now = Date()
        let old = now.addingTimeInterval(-8 * 86400)
        let clips = [
            Clip(kind: .text, content: marker, source: "Test", time: now),
            Clip(kind: .files, content: "mock.txt", files: [folder.appendingPathComponent("mock.txt")], time: old, work: true),
            Clip(kind: .picture, content: "mock image", image: Data([0,1,2,3]), time: old, star: true,
                 recognition: .finished("private search text")),
            Clip(kind: .link, content: "https://example.org", time: old)
        ]
        try store.save(clips)
        let data = try Data(contentsOf: url)
        precondition(data.range(of: Data(marker.utf8)) == nil)
        let restored = try store.load()
        precondition(restored.map(\.identity) == clips.map(\.identity))
        precondition(restored.map(\.id) == clips.map(\.id))
        precondition(restored[2].recognition == .pending)
        var history = History()
        for clip in restored.reversed() { history.insert(clip) }
        history.prune(days: 7, now: now)
        precondition(history.clips.map(\.id) == Array(clips.prefix(3)).map(\.id))
        history.toggle(clips[2].id, now: now)
        history.prune(days: 7, now: now)
        precondition(history.clips.count == 3 && history.clips[2].time == old)
        try store.save(history.clips)
        let afterRestart = try store.load()
        precondition(afterRestart[2].unprotectedAt == now)
        var restarted = History()
        for item in afterRestart.reversed() { restarted.insert(item) }
        restarted.prune(days: 7, now: now.addingTimeInterval(6 * 86400))
        precondition(restarted.clips.count == 3)
        restarted.prune(days: 7, now: now.addingTimeInterval(8 * 86400))
        precondition(restarted.clips.count == 1 && restarted.clips[0].work)
        try data.write(to: url)
        history.limit = 1
        history.prune(days: 7)
        precondition(history.clips.count == 1 && history.clips[0].work)
        print("Archive round trip, encrypted bytes, expiry, protected records and limits passed")
        let noKey = Archive(url: url) { _ in throw VaultError.unavailable }
        do { try noKey.save(clips); fatalError("saved without key") } catch {}
        let untouched = try Data(contentsOf: url)
        precondition(untouched == data)
        var damaged = data
        damaged[damaged.count - 1] ^= 1
        try damaged.write(to: url)
        do { _ = try store.load(); fatalError("accepted damaged data") } catch {}
        let writer = ArchiveWriter(store)
        for n in 0..<30 { writer.submit(Array(clips.prefix(n % 4 + 1))) { _ in } }
        precondition(writer.flush())
        let last = try store.load()
        precondition(last.count == 2)
        writer.submit(clips) { _ in }
        try writer.clear()
        precondition(!FileManager.default.fileExists(atPath: url.path))
        print("Unavailable key, tamper detection, rapid writes, flush and erase passed")
        try sessionAccess(in: folder, key: key, clips: clips)

    }
    @MainActor static func sessionAccess(in folder: URL, key: SymmetricKey, clips: [Clip]) throws {
        let url = folder.appendingPathComponent("session.enc")
        let original = Archive(url: url) { _ in key }
        try original.save(clips)
        let originalData = try Data(contentsOf: url)
        var accesses = 0
        var allowed = false
        let archive = Archive.usingSessionKey(at: url) { create in
            precondition(!create)
            accesses += 1
            guard allowed else { throw VaultError.unavailable }
            return key
        }
        let writer = ArchiveWriter(archive)
        writer.submit([clips[0]]) { _ in }
        precondition(!writer.flush() && accesses == 0)
        do {
            try archive.prepare()
            preconditionFailure("Denied authorization must fail")
        } catch VaultError.unavailable {}
        writer.submit([clips[1]]) { _ in }
        precondition(!writer.flush() && accesses == 1)
        let retained = try Data(contentsOf: url)
        precondition(retained == originalData)

        allowed = true
        try archive.prepare()
        let unlocked = try archive.load()
        precondition(unlocked.map(\.id) == clips.map(\.id))
        for clip in clips { writer.submit([clip]) { _ in } }
        precondition(writer.flush())
        try archive.prepare()
        let finalHistory = try archive.load()
        precondition(accesses == 2 && finalHistory.map(\.id) == [clips.last!.id])
        print("Authorization is explicit and a single unlock covers background saves")
    }

}
