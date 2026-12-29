import AppKit

/// A light link with Ikooniko (app icons are Ikooniko's work): "Another icon in Ikooniko…" on an app in My Dock
/// opens Ikooniko on that app. Through Nuviko Link: Dockiko opens Ikooniko, asks who is there (`nuviko.hello`),
/// and only when Ikooniko answers that it can (`open-app` in its features) sends one message with the bundle ID.
/// No paths, nothing else. No answer in 10 seconds: Dockiko stops; Ikooniko is open then anyway.
final class IkoonikoLink {
    static let shared = IkoonikoLink()
    static let bundleID = "io.github.catelixs.ikooniko"
    static let openApp = Notification.Name("io.github.catelixs.ikooniko.open-app")
    static let feature = "open-app"

    static var appURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) }
    /// A test copy never opens or talks to Ikooniko.
    static var isInstalled: Bool { !AppInfo.isTest && appURL != nil }

    /// An app with a name of its own, outside macOS itself (macOS keeps its own apps as they are).
    static func canChange(_ path: String) -> Bool {
        guard !path.hasPrefix("/System/"), let id = Bundle(path: path)?.bundleIdentifier, !id.isEmpty else { return false }
        return id != bundleID
    }

    /// The features Ikooniko named in its answer.
    static func features(in info: [AnyHashable: Any]?) -> [String] {
        (info?["features"] as? String ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private var wanted: String?
    private var observer: NSObjectProtocol?
    private var timeout: Timer?

    func changeIcon(of path: String) {
        guard let url = Self.appURL, Self.canChange(path), let id = Bundle(path: path)?.bundleIdentifier else { NSSound.beep(); return }
        stop()
        wanted = id
        observer = DistributedNotificationCenter.default().addObserver(forName: NuvikoLink.here, object: Self.bundleID, queue: .main) { [weak self] note in
            self?.heard(note.userInfo)
        }
        timeout = Timer.scheduledTimer(withTimeInterval: 10, repeats: false) { [weak self] _ in self?.stop() }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { [weak self] _, error in
            DispatchQueue.main.async {
                guard let self, self.wanted == id else { return }
                if error != nil { self.stop(); NSSound.beep(); return }
                self.askWho()
                // Just started, it may not listen yet: ask once more.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if self.wanted == id { self.askWho() } }
            }
        }
    }

    private func askWho() {
        DistributedNotificationCenter.default().postNotificationName(NuvikoLink.hello, object: nil, userInfo: nil, deliverImmediately: true)
    }

    private func heard(_ info: [AnyHashable: Any]?) {
        guard let id = wanted else { return }
        stop()
        if Self.features(in: info).contains(Self.feature) {
            DistributedNotificationCenter.default().postNotificationName(Self.openApp, object: id, userInfo: nil, deliverImmediately: true)
        } else {
            let alert = NSAlert()
            alert.messageText = L("Ikooniko is open")
            alert.informativeText = L("This version of Ikooniko cannot open an app from Dockiko yet. Choose the app in Ikooniko, or update Ikooniko in Nuviko.")
            alert.addButton(withTitle: L("OK"))
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    private func stop() {
        if let observer { DistributedNotificationCenter.default().removeObserver(observer) }
        observer = nil
        timeout?.invalidate()
        timeout = nil
        wanted = nil
    }
}
