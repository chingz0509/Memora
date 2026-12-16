import AppKit
import Combine

struct AppVersion: Comparable {
    let version: String
    let build: Int
    private let components: [Int]

    init?(_ version: String, build: Int) {
        let parts = version.components(separatedBy: ".")
        let numbers = parts.compactMap { Int($0) }
        guard numbers.count == 3, numbers.allSatisfy({ $0 >= 0 }),
              numbers.map(String.init).joined(separator: ".") == version, build >= 0 else { return nil }
        self.version = version
        self.build = build
        components = numbers
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.components + [lhs.build]).lexicographicallyPrecedes(rhs.components + [rhs.build])
    }

    static let current: Self = {
        #if PREVIEW
        let info = NSDictionary(contentsOfFile: "Resources/Info.plist")!
        #else
        let info = Bundle.main.infoDictionary!
        #endif
        return Self(info["CFBundleShortVersionString"] as! String,
                    build: Int(info["CFBundleVersion"] as! String)!)!
    }()
    var label: String { build > 0 ? "\(version) · 构建 \(build)" : version }
}

struct PublishedUpdate: Equatable {
    static let repository = "https://github.com/chingz0509/Memora/releases"
    let version: AppVersion
    let notes: String
    let download: URL
    let size: Int
    var details: URL { URL(string: "\(Self.repository)/tag/v\(version.version)")! }
    var id: String { download.lastPathComponent }

    // Keep only the chosen build and its notes, and revalidate it on next launch.
    var cache: Data? {
        let asset = Release.Asset(name: id, state: "uploaded", size: size)
        let item = Release(draft: false, tag_name: "v" + version.version, body: notes, assets: [asset])
        return try? JSONEncoder().encode([item])
    }

    private struct Release: Codable {
        struct Asset: Codable {
            let name: String
            let state: String
            let size: Int
        }
        let draft: Bool
        let tag_name: String
        let body: String?
        let assets: [Asset]
    }

    // Memora publishes betas, and one release can contain several builds.
    // Derive the URL from a canonical tag and filename, never from release text or a redirect.
    static func latest(in data: Data) throws -> Self {
        let releases = try JSONDecoder().decode([Release].self, from: data)
        var best: Self?
        for release in releases where !release.draft && release.tag_name.hasPrefix("v") {
            let number = String(release.tag_name.dropFirst())
            guard AppVersion(number, build: 0) != nil else { continue }
            let prefix = "Memora-\(number)"
            let suffix = "-Universal.zip"
            for asset in release.assets where asset.state == "uploaded" && asset.size > 0 {
                let build: Int
                if asset.name == prefix + suffix {
                    build = 0 // Older releases without a build suffix.
                } else {
                    let start = prefix + "-Build"
                    let raw = asset.name.dropFirst(start.count).dropLast(suffix.count)
                    guard let value = Int(raw), value > 0,
                          asset.name == start + String(value) + suffix else { continue }
                    build = value
                }
                guard let version = AppVersion(number, build: build),
                      best.map({ $0.version < version }) ?? true,
                      let url = URL(string: "\(repository)/download/\(release.tag_name)/\(asset.name)") else { continue }
                let lines = (release.body ?? "").components(separatedBy: .newlines)
                let bullets = lines.filter { $0.hasPrefix("- ") || $0.hasPrefix("* ") }
                let summary = bullets.isEmpty ? lines.filter { !$0.isEmpty && !$0.hasPrefix("#") } : bullets
                let text = summary.prefix(6).joined(separator: "\n").replacingOccurrences(of: "**", with: "")
                best = Self(version: version, notes: String(text.prefix(900)), download: url, size: asset.size)
            }
        }
        guard let best else { throw URLError(.cannotParseResponse) }
        return best
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

@MainActor final class UpdateChecker: ObservableObject {
    private enum Key {
        static let automatic = "Memora.updates.automatic"
        static let skipped = "Memora.updates.skipped"
        static let checked = "Memora.updates.checked"
        static let cached = "Memora.updates.cached"
    }
    private let defaults: UserDefaults
    private let current: AppVersion
    private let fetch: () async throws -> Data
    private var pending: Task<Void, Never>?
    @Published private(set) var automatic: Bool
    @Published private(set) var checking = false
    @Published private(set) var lastChecked: Date?
    @Published private(set) var latest: PublishedUpdate?
    @Published private(set) var failure: String?
    @Published private(set) var skipped: String?
    var available: PublishedUpdate? {
        guard let latest, current < latest.version else { return nil }
        return latest
    }
    var reminder: PublishedUpdate? {
        guard let available, skipped != available.id else { return nil }
        return available
    }

    init(defaults: UserDefaults = .standard, current: AppVersion = .current,
         fetch: @escaping () async throws -> Data = UpdateChecker.request) {
        self.defaults = defaults
        self.current = current
        self.fetch = fetch
        automatic = defaults.bool(forKey: Key.automatic)
        skipped = defaults.string(forKey: Key.skipped)
        if let cached = defaults.data(forKey: Key.cached), let update = try? PublishedUpdate.latest(in: cached) {
            latest = update
            lastChecked = defaults.object(forKey: Key.checked) as? Date
        }
    }

    nonisolated static func request() async throws -> Data {
        let url = URL(string: "https://api.github.com/repos/chingz0509/Memora/releases?per_page=20")!
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForResource = 20
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue("Memora-UpdateCheck", forHTTPHeaderField: "User-Agent")
        let (bytes, response) = try await session.bytes(for: request, delegate: NoRedirects())
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, http.url == url else {
            throw URLError(.badServerResponse)
        }
        var data = Data()
        for try await byte in bytes {
            guard data.count < 1_048_576 else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        return data
    }

    func setAutomatic(_ enabled: Bool) {
        automatic = enabled
        defaults.set(enabled, forKey: Key.automatic)
        if enabled {
            checkIfDue()
        } else {
            pending?.cancel()
            pending = nil
            checking = false
        }
    }

    func checkIfDue(now: Date = Date()) {
        guard automatic else { return }
        if let lastChecked, (0..<86400).contains(now.timeIntervalSince(lastChecked)) { return }
        check()
    }

    func check() {
        guard !checking else { return }
        checking = true
        failure = nil
        pending = Task { [weak self, fetch] in
            do {
                let data = try await fetch()
                let update = try PublishedUpdate.latest(in: data)
                guard let self, !Task.isCancelled else { return }
                self.latest = update
                self.lastChecked = Date()
                self.defaults.set(update.cache, forKey: Key.cached)
                self.defaults.set(self.lastChecked, forKey: Key.checked)
            } catch {
                guard !Task.isCancelled else { return }
                self?.failure = "暂时无法获取版本信息。请检查网络或稍后再试。"
            }
            self?.checking = false
            self?.pending = nil
        }
    }

    func skip() {
        guard let available else { return }
        skipped = available.id
        defaults.set(available.id, forKey: Key.skipped)
    }
}
