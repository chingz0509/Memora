import Darwin
import Foundation

@main struct InstanceLockTest {
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("instance.lock")
        guard let owner = try InstanceLock.acquire(at: url) else { fatalError("First launch could not acquire its lock") }
        let duplicate = try InstanceLock.acquire(at: url)
        precondition(duplicate == nil, "A duplicate launch acquired the same lock")
        close(owner)
        precondition(FileManager.default.fileExists(atPath: url.path))
        guard let restarted = try InstanceLock.acquire(at: url) else { fatalError("The lock survived process shutdown") }
        close(restarted)
        print("Single-instance lock excludes duplicates and permits restart")
    }
}
