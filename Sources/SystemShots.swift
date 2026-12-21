import AppKit
import CoreServices
import ImageIO
import UniformTypeIdentifiers

/// Subscribe to new files only. No initial directory scan or Spotlight index is needed.
@MainActor final class SystemShotMonitor {
    private final class Events {
        var receive: ((String, UInt32) -> Void)?
    }

    private let events = Events()
    private var stream: FSEventStreamRef?
    private let directoryPath: String
    private let started = Date()
    private let queue = DispatchQueue(label: "Memora.systemScreenshots", qos: .utility)
    private weak var owner: Controller?
    private var pending = Set<String>()
    private var handled = Set<ino_t>()

    init?(folder: URL, owner: Controller) {
        self.owner = owner
        let fd = open(folder.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        // FSEvents uses physical paths (for example, /private/var instead of /var).
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        guard fcntl(fd, F_GETPATH, &buffer) == 0 else { return nil }
        directoryPath = String(cString: buffer)
        events.receive = { [weak self] path, flags in self?.event(path, flags) }
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(events).toOpaque(),
            retain: { ptr in _ = Unmanaged<Events>.fromOpaque(ptr!).retain(); return ptr },
            release: { ptr in Unmanaged<Events>.fromOpaque(ptr!).release() }, copyDescription: nil)
        let flags = UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagWatchRoot)
        guard let stream = FSEventStreamCreate(nil, { _, info, count, paths, flags, _ in
            guard let info else { return }
            let events = Unmanaged<Events>.fromOpaque(info).takeUnretainedValue()
            let names = paths.assumingMemoryBound(to: UnsafePointer<CChar>.self)
            for i in 0..<count {
                events.receive?(String(cString: names[i]), flags[i])
            }
        }, &context, [directoryPath] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.12, flags)
        else { return nil }
        FSEventStreamSetDispatchQueue(stream, .main)
        guard FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            return nil
        }
        self.stream = stream
    }

    deinit {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
    }

    private func event(_ path: String, _ flags: UInt32) {
        guard let owner, owner.systemShots === self else { return }
        if flags & UInt32(kFSEventStreamEventFlagRootChanged | kFSEventStreamEventFlagMustScanSubDirs) != 0 {
            owner.systemShots = nil
            owner.screenshotWarning = "截图收录暂时中断，将自动重试。"
            return
        }
        guard flags & UInt32(kFSEventStreamEventFlagItemIsFile) != 0,
              flags & UInt32(kFSEventStreamEventFlagItemCreated | kFSEventStreamEventFlagItemRenamed) != 0 else { return }
        let url = URL(fileURLWithPath: path, isDirectory: false)
        guard url.deletingLastPathComponent().path == directoryPath,
              !url.lastPathComponent.hasPrefix("."),
              ["png","jpg","jpeg","tiff","tif","heic","heif"].contains(url.pathExtension.lowercased()),
              pending.insert(path).inserted else { return }
        enqueue(path, source: owner.targetApp?.bundleIdentifier ?? "", attempt: 0)
    }

    // Metadata can arrive after the rename. Wait between attempts without
    // blocking other screenshots, and invalidate all work when recording stops.
    private func enqueue(_ path: String, source: String, attempt: Int) {
        guard let owner else { return }
        let allowed = owner.canRecordScreenshot(from: source) &&
            owner.canRecordScreenshot(from: owner.targetApp?.bundleIdentifier ?? "")
        let delays = [0.1, 0.35, 1.0, 2.0]
        queue.asyncAfter(deadline: .now() + delays[attempt]) { [weak self, started] in
            guard self != nil else { return }
            let shot = SystemShot.read(path: path, after: started, allowed: allowed)
            DispatchQueue.main.async { [weak self] in
                guard let self, let owner = self.owner, owner.systemShots === self else { return }
                if shot == nil && allowed && attempt + 1 < delays.count {
                    self.enqueue(path, source: source, attempt: attempt + 1)
                    return
                }
                self.pending.remove(path)
                guard let shot, self.handled.insert(shot.id).inserted,
                      let clip = shot.clip, owner.prefs.collectScreenshots == true,
                      owner.canRecordScreenshot(from: source),
                      owner.canRecordScreenshot(from: owner.targetApp?.bundleIdentifier ?? "") else { return }
                owner.insertClip(clip)
            }
        }
    }
}

struct SystemShot {
    let id: ino_t
    let clip: Clip?
    static let marker = "com.apple.metadata:kMDItemIsScreenCapture"

    private static func marked(_ fd: Int32) -> Bool {
        var buffer = [UInt8](repeating: 0, count: 1024)
        let size = fgetxattr(fd, marker, &buffer, buffer.count, 0, 0)
        guard size > 0 else { return false }
        let data = Data(buffer.prefix(size))
        func affirmative(_ value: String?) -> Bool {
            guard let value else { return false }
            return ["1", "true", "yes"].contains(value.lowercased())
        }
        if affirmative(String(data: data, encoding: .utf8)) { return true }
        let value = try? PropertyListSerialization.propertyList(from: data, format: nil)
        return (value as? NSNumber)?.boolValue == true || affirmative(value as? String)
    }

    static func read(path: String, after start: Date, allowed: Bool) -> SystemShot? {
        var info = stat()
        guard lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1 else { return nil }
        let birth = info.st_birthtimespec
        let created = Date(timeIntervalSince1970: Double(birth.tv_sec) + Double(birth.tv_nsec) / 1e9)
        guard created >= start else { return nil }
        let id = info.st_ino
        guard allowed else { return SystemShot(id: id, clip: nil) }
        guard getxattr(path, marker, nil, 0, 0, XATTR_NOFOLLOW) > 0 else { return nil }
        let fd = open(path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        guard fstat(fd, &info) == 0, info.st_ino == id, marked(fd),
              info.st_size > 0, info.st_size <= 16 * 1024 * 1024 else { return nil }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
        guard let bytes = try? file.read(upToCount: Int(info.st_size)), bytes.count == info.st_size,
              let image = imageClip(bytes, created: created) else { return nil }
        return SystemShot(id: id, clip: image)
    }

    private static func imageClip(_ data: Data, created: Date) -> Clip? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetStatus(src) == .statusComplete, CGImageSourceGetCount(src) == 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any],
              let width = properties[kCGImagePropertyPixelWidth as String] as? Int,
              let height = properties[kCGImagePropertyPixelHeight as String] as? Int,
              width > 0, height > 0, Double(width) * Double(height) <= 24_000_000,
              let format = CGImageSourceGetType(src) as String? else { return nil }
        var image = data
        if format != UTType.png.identifier && format != UTType.tiff.identifier {
            guard let cg = CGImageSourceCreateImageAtIndex(src, 0, nil),
                  let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]),
                  png.count <= 16 * 1024 * 1024 else { return nil }
            image = png
        }
        return Clip(kind: .picture, content: "\(width) × \(height)", image: image, source: "系统截图", time: created)
    }
}

@MainActor extension Controller {
    var systemShotDirectory: URL {
        let location = prefs.screenshotDirectory ??
            UserDefaults.standard.persistentDomain(forName: "com.apple.screencapture")?["location"] as? String
        if let location {
            let path = (location as NSString).expandingTildeInPath
            if path.hasPrefix("/") { return URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL }
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    }

    func refreshSystemShotsIfNeeded() {
        guard prefs.records(.picture), prefs.collectScreenshots == true, Date() >= nextFolderCheck,
              systemShots == nil || prefs.screenshotDirectory == nil else { return }
        refreshSystemShots()
    }

    func refreshSystemShots(restart: Bool = false) {
        nextFolderCheck = Date().addingTimeInterval(3)
        guard !demo, recording, !locked, prefs.records(.picture), prefs.collectScreenshots == true else {
            systemShots = nil
            screenshotFolder = nil
            screenshotWarning = ""
            return
        }
        let folder = systemShotDirectory
        if !restart && screenshotFolder == folder && systemShots != nil { return }
        systemShots = nil
        screenshotFolder = folder
        systemShots = SystemShotMonitor(folder: folder, owner: self)
        screenshotWarning = systemShots == nil ? "暂时无法访问截图文件夹，将自动重试。请检查权限或重新选择。" : ""
    }

    func pickScreenshotDirectory() {
        let picker = NSOpenPanel()
        picker.title = "选择系统截图保存位置"
        picker.canChooseFiles = false
        picker.canChooseDirectories = true
        picker.directoryURL = systemShotDirectory
        guard picker.runModal() == .OK, let url = picker.url else { return }
        prefs.screenshotDirectory = url.path
        refreshSystemShots(restart: true)
    }
}
