import Foundation
import CryptoKit
import Security

// Keep the archive key in the login keychain, separate from Application Support.
enum VaultKey {
    static func fetch(create: Bool, service: String = "local.memora.clipboard.v1") throws -> SymmetricKey {
        let lookup: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "history"
        ]
        var request = lookup
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 {
            return SymmetricKey(data: data)
        }
        guard status == errSecItemNotFound && create else { throw VaultError.unavailable }
        let key = SymmetricKey(size: .bits256)
        var entry = lookup
        entry[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(entry as CFDictionary, nil) == errSecSuccess else { throw VaultError.unavailable }
        return key
    }
}

enum VaultError: Error { case unavailable, invalid }

struct LibrarySnapshot: Codable {
    let clips: [Clip]
    let groups: [ClipGroup]
}

private final class ArchiveKeySession {
    private let lock = NSLock()
    private var cached: SymmetricKey?

    func current() throws -> SymmetricKey {
        lock.lock()
        defer { lock.unlock() }
        guard let cached else { throw VaultError.unavailable }
        return cached
    }

    @MainActor func prepare(create: Bool, fetch: (Bool) throws -> SymmetricKey) throws {
        if (try? current()) != nil { return }
        let key = try fetch(create)
        lock.lock()
        cached = key
        lock.unlock()
    }
}

struct Archive {
    let url: URL
    private let prepareKey: @MainActor (Bool) throws -> Void
    private let key: (Bool) throws -> SymmetricKey

    init(url: URL, prepareKey: (@MainActor (Bool) throws -> Void)? = nil,
         key: @escaping (Bool) throws -> SymmetricKey) {
        self.url = url
        self.prepareKey = prepareKey ?? { _ = try key($0) }
        self.key = key
    }

    static func usingSessionKey(at url: URL, fetch: @escaping (Bool) throws -> SymmetricKey) -> Archive {
        let session = ArchiveKeySession()
        return Archive(url: url, prepareKey: { try session.prepare(create: $0, fetch: fetch) }) { _ in
            try session.current()
        }
    }

    static var local: Archive {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return usingSessionKey(at: base.appendingPathComponent("Memora/history-v1.enc")) {
            try VaultKey.fetch(create: $0)
        }
    }

    @MainActor func prepare() throws {
        try prepareKey(!FileManager.default.fileExists(atPath: url.path))
    }

    func load() throws -> [Clip] { try loadLibrary().clips }
    func loadLibrary() throws -> LibrarySnapshot {
        let data: Data
        do { data = try Data(contentsOf: url) }
        catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return LibrarySnapshot(clips: [], groups: [])
        }
        let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key(false))
        let decoder = PropertyListDecoder()
        if let library = try? decoder.decode(LibrarySnapshot.self, from: plain) { return library }
        // Up to 0.5.3 the encrypted payload was a bare array.
        return LibrarySnapshot(clips: try decoder.decode([Clip].self, from: plain), groups: [])
    }
    func erase() throws {
        do { try FileManager.default.removeItem(at: url) }
        catch let error as CocoaError where error.code == .fileNoSuchFile { return }
    }
    func save(_ clips: [Clip], groups: [ClipGroup] = []) throws {
        if clips.isEmpty && groups.isEmpty { try erase(); return }
        let manager = FileManager.default
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let secret = try key(!manager.fileExists(atPath: url.path))
        let payload = try groups.isEmpty ? encoder.encode(clips) :
            encoder.encode(LibrarySnapshot(clips: clips, groups: groups))
        let box = try AES.GCM.seal(payload, using: secret)
        guard let data = box.combined else { throw VaultError.invalid }
        try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: .atomic)
    }
}

// Only the latest pending snapshot is needed. Serial writes also make erase a barrier.
final class ArchiveWriter {
    private let queue = DispatchQueue(label: "Memora.archive", qos: .utility)
    private let archive: Archive
    private var pending: DispatchWorkItem?
    private var revision = 0
    private var failed = false

    init(_ archive: Archive) { self.archive = archive }
    @MainActor func submit(_ clips: [Clip], groups: [ClipGroup] = [], completion: @escaping (Bool) -> Void) {
        revision += 1
        let current = revision
        pending?.cancel()
        let job = DispatchWorkItem { [self] in
            do { try archive.save(clips, groups: groups); failed = false }
            catch { failed = true }
            let ok = !failed
            DispatchQueue.main.async { [self] in
                if revision == current { pending = nil; completion(ok) }
            }
        }
        pending = job
        queue.async(execute: job)
    }
    @MainActor func flush() -> Bool { queue.sync { !failed } }
    // Switch storage scopes only after old writes have drained and the replacement succeeded.
    @MainActor func replace(with snapshot: LibrarySnapshot) throws {
        try queue.sync {
            try archive.save(snapshot.clips, groups: snapshot.groups)
            failed = false
        }
        revision += 1
        pending = nil
    }
    @MainActor func clear() throws {
        try replace(with: LibrarySnapshot(clips: [], groups: []))
    }
}
