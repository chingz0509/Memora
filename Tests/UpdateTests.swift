import Foundation

@main struct UpdateTests {
    static func release(_ version: String, _ builds: [Int], draft: Bool = false) -> [String: Any] {
        let assets = builds.map { build -> [String: Any] in
            let suffix = build == 0 ? "" : "-Build\(build)"
            return ["name": "Memora-\(version)\(suffix)-Universal.zip", "size": 100, "state": "uploaded",
                    "browser_download_url": "https://example.org/other.zip"]
        }
        return ["tag_name": "v" + version, "draft": draft, "prerelease": true,
                "body": "## 发布\n- **更新检查** 支持预发布版\n### 安装", "assets": assets]
    }

    @MainActor static func settle(_ checker: UpdateChecker) async throws {
        for _ in 0..<100 where checker.checking { try await Task.sleep(for: .milliseconds(10)) }
        precondition(!checker.checking)
    }

    @MainActor static func main() async throws {
        if CommandLine.arguments.contains("--live") {
            let data = try await UpdateChecker.request()
            let value = try PublishedUpdate.latest(in: data)
            print(value.version.label, value.download.absoluteString, value.notes.prefix(75))
            return
        }
        let current = AppVersion("0.5.0", build: 9)!
        precondition(current < AppVersion("0.5.0", build: 10)!)
        precondition(current < AppVersion("0.5.1", build: 0)!)
        precondition(AppVersion("0.9.9", build: 150)! < AppVersion("0.10.0", build: 1)!)
        for bad in ["", "1", "1.2.3.4", "1..0", "-1.2.3", "1.02.3", "1.2.3/other", "1.2.3-rc"] {
            precondition(AppVersion(bad, build: 1) == nil)
        }
        var bad = release("8.0.0", [])
        bad["assets"] = [
            ["name":"Memora-8.0.0-Build1-Universal.zip", "state":"new", "size":1],
            ["name":"Memora-8.0.0-Build2-Universal.zip", "state":"uploaded", "size":0],
            ["name":"Memora-8.0.0-Build3-Universal.zip/other", "state":"uploaded", "size":1]
        ]
        for invalid in [Data(), Data("[]".utf8), try JSONSerialization.data(withJSONObject: [bad])] {
            precondition((try? PublishedUpdate.latest(in: invalid)) == nil)
        }
        let data = try JSONSerialization.data(withJSONObject: [release("0.5.0", [9, 10, 0]),
            release("9.0.0", [90], draft: true), bad, release("0.4.1", [999])])
        let best = try PublishedUpdate.latest(in: data)
        precondition(best.version.build == 10 && best.notes == "- 更新检查 支持预发布版")
        precondition(best.download.absoluteString == "https://github.com/chingz0509/Memora/releases/download/v0.5.0/Memora-0.5.0-Build10-Universal.zip")
        let name = "Memora.test." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        var count = 0
        let checker = UpdateChecker(defaults: defaults, current: current) { count += 1; return data }
        checker.checkIfDue()
        precondition(!checker.automatic && !checker.checking)
        checker.setAutomatic(true)
        checker.check()
        try await settle(checker)
        precondition(count == 1 && checker.reminder == best)
        checker.checkIfDue(now: checker.lastChecked!.addingTimeInterval(86399))
        precondition(!checker.checking)
        checker.checkIfDue(now: checker.lastChecked!.addingTimeInterval(86400))
        try await settle(checker)
        precondition(count == 2)
        checker.skip()
        precondition(checker.reminder == nil && checker.available == best)
        let next = UpdateChecker(defaults: defaults, current: current) {
            try JSONSerialization.data(withJSONObject: [release("0.5.0", [11])])
        }
        precondition(next.automatic && next.latest == best && next.reminder == nil)
        next.check()
        try await settle(next)
        precondition(next.reminder?.version.build == 11)
        next.setAutomatic(false)
        let failed = UpdateChecker(defaults: defaults, current: AppVersion("0.5.1", build: 11)!) {
            throw URLError(.notConnectedToInternet)
        }
        precondition(!failed.automatic && failed.available == nil)
        failed.check()
        try await settle(failed)
        precondition(failed.failure != nil && failed.lastChecked == next.lastChecked)
        let waiting = UpdateChecker(defaults: defaults, current: current) {
            try await Task.sleep(for: .seconds(5))
            return data
        }
        waiting.checkIfDue(now: Date.distantFuture)
        precondition(!waiting.checking)
        waiting.setAutomatic(true)
        waiting.checkIfDue(now: Date.distantFuture)
        precondition(waiting.checking)
        waiting.setAutomatic(false)
        await Task.yield()
        precondition(!waiting.checking && waiting.failure == nil)
        print("Update parsing, fixed download origin, build sorting, reminders, persistence, offline and cancellation passed")
    }
}
