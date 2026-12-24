import AppKit
import CryptoKit

/// Looks on GitHub for a newer version, at most once a day, and installs it
/// when you ask for it. Only the question "what is the newest version?" goes out:
/// nothing about you, your Dock or your Mac is sent.
enum Updater {
    static let repository = "catelixs/Dockiko"
    static let bundleID = "io.github.catelixs.dockiko"
    static var releasesPage: URL { URL(string: "https://github.com/\(repository)/releases/latest")! }
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    struct Release: Equatable {
        let version: String
        let download: URL
        /// SHA-256 of the disk image, as GitHub calculated it.
        let digest: String
    }
    enum Result { case newer(Release), upToDate, failed }
    private struct Problem: Error { let text: String }
    private static let lastCheckKey = "lastUpdateCheck"

    private static var latest: URL {
        #if DEBUG
        // Only in a debug build: a release never takes its updates from anywhere else.
        if let test = ProcessInfo.processInfo.environment["DOCKIKO_UPDATE_TEST"].flatMap(URL.init) { return test }
        #endif
        return URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    }

    /// True when the app runs straight from the disk image or from the hidden
    /// place macOS uses for downloads that were not moved yet.
    static var isRunningFromDownload: Bool {
        let path = Bundle.main.bundlePath
        return path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/")
    }

    // MARK: - Checking

    @MainActor static func checkDaily(enabled: Bool, _ completion: @escaping (Release) -> Void) {
        let last = UserDefaults.standard.object(forKey: lastCheckKey) as? Date ?? .distantPast
        guard enabled, Bundle.main.bundleIdentifier == bundleID,
              Date().timeIntervalSince(last) > 86_400 || Date() < last else { return }
        check { if case let .newer(release) = $0 { completion(release) } }
    }

    /// Everyone who asked while the question was on its way gets the same answer.
    @MainActor private static var waiting: [@MainActor (Result) -> Void] = []
    /// An answer stays good for a minute, so pressing "Check" again and again asks GitHub once
    /// (GitHub allows 60 questions an hour).
    @MainActor private static var recent: (time: Double, result: Result)?

    @MainActor static func check(_ completion: @escaping @MainActor (Result) -> Void) {
        if let recent, ProcessInfo.processInfo.systemUptime - recent.time < 60 { return completion(recent.result) }
        waiting.append(completion)
        guard waiting.count == 1 else { return }
        var request = URLRequest(url: latest, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Dockiko", forHTTPHeaderField: "User-Agent")
        request.httpShouldHandleCookies = false
        URLSession.shared.dataTask(with: request) { data, response, _ in
            let release = (response as? HTTPURLResponse)?.statusCode == 200 ? data.flatMap(release) : nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let result: Result
                    if let release {
                        UserDefaults.standard.set(Date(), forKey: lastCheckKey)
                        result = isNewer(release.version, than: version) ? .newer(release) : .upToDate
                        recent = (ProcessInfo.processInfo.systemUptime, result)
                    } else { result = .failed }
                    let all = waiting
                    waiting = []
                    all.forEach { $0(result) }
                }
            }
        }.resume()
    }

    /// Dockiko is a few megabytes: anything much larger is not an update of Dockiko.
    private static let largest = 200 << 20

    /// Only a file from a release of Dockiko itself, on GitHub.
    static func isOurs(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == "github.com" && url.user == nil && url.port == nil && !url.path.contains("..") && url.path.lowercased().hasPrefix("/\(repository)/releases/download/".lowercased())
    }

    static func release(from answer: Data) -> Release? {
        guard let json = try? JSONSerialization.jsonObject(with: answer) as? [String: Any], let tag = json["tag_name"] as? String,
              let file = (json["assets"] as? [[String: Any]])?.first(where: { $0["name"] as? String == "Dockiko.dmg" }),
              let url = (file["browser_download_url"] as? String).flatMap(URL.init), isOurs(url) || latest.scheme == "http", file["size"] as? Int ?? 0 <= largest,
              let digest = file["digest"] as? String, digest.hasPrefix("sha256:"),
              tag.range(of: "^[vV]?[0-9]{1,4}(\\.[0-9]{1,4}){0,3}\\z", options: .regularExpression) != nil else { return nil }
        return Release(version: tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")), download: url, digest: String(digest.dropFirst(7)))
    }

    static func isNewer(_ a: String, than b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }

    // MARK: - Installing

    /// False when the app cannot replace itself: it runs from the disk image, or
    /// is in a folder that belongs to someone else.
    static var canInstall: Bool {
        !isRunningFromDownload && Bundle.main.bundlePath.hasSuffix(".app")
            && FileManager.default.isWritableFile(atPath: Bundle.main.bundleURL.deletingLastPathComponent().path)
    }

    /// Puts the new version in place of this one. The current app stays as it is
    /// until the new one has been checked completely.
    static func install(_ release: Release) async throws {
        let files = FileManager.default, app = Bundle.main.bundleURL
        let work = files.temporaryDirectory.appendingPathComponent("Dockiko-Update-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: work) }

        let image = work.appendingPathComponent("Dockiko.dmg")
        let (download, response) = try await URLSession.shared.download(from: release.download)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Problem(text: "download") }
        try files.moveItem(at: download, to: image)
        guard let size = try image.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= largest else { throw Problem(text: "size") }
        let hash = SHA256.hash(data: try Data(contentsOf: image, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
        guard hash == release.digest.lowercased() else { throw Problem(text: "digest") }

        let disk = work.appendingPathComponent("disk", isDirectory: true)
        try run("/usr/bin/hdiutil", ["attach", image.path, "-nobrowse", "-readonly", "-noautoopen", "-quiet", "-mountpoint", disk.path])
        defer { try? run("/usr/bin/hdiutil", ["detach", disk.path, "-force", "-quiet"]) }
        // On the same disk as the app, so putting it in place is one step.
        let near = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? files.removeItem(at: near) }
        let new = near.appendingPathComponent("Dockiko.app")
        // A link on the disk image could point anywhere on the Mac.
        guard try disk.appendingPathComponent("Dockiko.app").resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { throw Problem(text: "link") }
        try run("/usr/bin/ditto", [disk.appendingPathComponent("Dockiko.app").path, new.path])
        try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", new.path])
        let info = NSDictionary(contentsOf: new.appendingPathComponent("Contents/Info.plist"))
        guard info?["CFBundleIdentifier"] as? String == bundleID,
              info?["CFBundleShortVersionString"] as? String == release.version else { throw Problem(text: "contents") }
        _ = try files.replaceItemAt(app, withItemAt: new)
    }

    /// Opens the new version as soon as this one has stopped.
    static func reopenAfterQuit() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "while kill -0 \"$0\" 2>/dev/null; do sleep 0.2; done; open \"$1\"",
                             "\(ProcessInfo.processInfo.processIdentifier)", Bundle.main.bundlePath]
        try? process.run()
    }

    private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Problem(text: tool) }
    }
}

// MARK: - In the app

/// What the window shows about updates.
@MainActor final class Updates: ObservableObject {
    static let shared = Updates()
    @Published private(set) var available: Updater.Release?
    @Published private(set) var note: String?
    @Published private(set) var isUpdating = false

    /// The daily check: quiet, without pop-ups. Only when it is on, and never in a test.
    func checkDaily() {
        guard !AppInfo.isTest, NuvikoOnline.shared.isOnline else { return }
        Updater.checkDaily(enabled: AppSettings.shared.values.checksForUpdates) { [weak self] in self?.available = $0 }
    }

    /// "Check now" in Settings.
    func checkNow() {
        guard !isUpdating, NuvikoOnline.shared.isOnline else { note = nil; return }
        note = L("Looking…")
        Updater.check { [weak self] result in
            guard let self else { return }
            switch result {
            case let .newer(release): (self.available, self.note) = (release, nil)
            case .upToDate: (self.available, self.note) = (nil, L("You have the newest version."))
            case .failed: self.note = L("Dockiko could not look. There may be no version on GitHub yet.")
            }
        }
    }

    /// Downloads, checks and installs the new version, then restarts. Your settings stay.
    func install() {
        guard let release = available, !isUpdating, NuvikoOnline.shared.isOnline else { return }
        guard Updater.canInstall else { NSWorkspace.shared.open(Updater.releasesPage); return }
        isUpdating = true
        note = L("Downloading the new version…")
        Task.detached(priority: .userInitiated) {
            let worked = (try? await Updater.install(release)) != nil
            await MainActor.run {
                self.isUpdating = false
                guard worked else {
                    self.note = L("Updating did not work; download it yourself.")
                    NSWorkspace.shared.open(Updater.releasesPage)
                    return
                }
                Updater.reopenAfterQuit()
                NSApp.terminate(nil)
            }
        }
    }
}
