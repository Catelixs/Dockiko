import AppKit

/// A light link with Ikooniko (app icons are Ikooniko's work): "Another icon in Ikooniko…" on an app in My Dock
/// opens Ikooniko on that app. Through Nuviko Link: Dockiko opens Ikooniko, asks who is there (`nuviko.hello`),
/// and only when Ikooniko answers that it can (`open-app` in its features) sends one message with the bundle ID.
/// A group works the same way (`open-group`, with the id of the group): Ikooniko finds its folder itself (see GroupFolders).
/// No paths, nothing else. No answer in 10 seconds: Dockiko stops; Ikooniko is open then anyway.
final class IkoonikoLink {
    static let shared = IkoonikoLink()
    static let bundleID = "io.github.catelixs.ikooniko"
    static let openApp = Notification.Name("io.github.catelixs.ikooniko.open-app")
    static let openGroup = Notification.Name("io.github.catelixs.ikooniko.open-group")

    /// What was asked: an app by its bundle ID, or a group by its id (and its folder, only for the help below).
    enum Wish: Equatable {
        case app(String), group(UUID, folder: String)

        /// The name of the feature Ikooniko must have.
        var feature: String { if case .app = self { return "open-app" } else { return "open-group" } }
        var message: (name: Notification.Name, object: String) {
            switch self {
            case .app(let id): return (IkoonikoLink.openApp, id)
            case .group(let id, _): return (IkoonikoLink.openGroup, id.uuidString)
            }
        }
    }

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

    private var wanted: Wish?
    private var observer: NSObjectProtocol?
    private var timeout: Timer?

    func changeIcon(of path: String) {
        guard Self.canChange(path), let id = Bundle(path: path)?.bundleIdentifier else { NSSound.beep(); return }
        ask(.app(id))
    }

    func changeIcon(ofGroup id: UUID) {
        GroupIcons.shared.folder(of: id) { folder in
            guard let folder else {
                ViewState.shared.message = L("The folder of this group could not be made, so it cannot have an icon of its own.")
                AppDelegate.shared?.openWindow(tab: .myDock)
                return
            }
            self.ask(.group(id, folder: folder))
        }
    }

    private func ask(_ wish: Wish) {
        guard let url = Self.appURL else { NSSound.beep(); return }
        stop()
        wanted = wish
        observer = DistributedNotificationCenter.default().addObserver(forName: NuvikoLink.here, object: Self.bundleID, queue: .main) { [weak self] note in
            self?.heard(note.userInfo)
        }
        timeout = Timer.scheduledTimer(withTimeInterval: 10, repeats: false) { [weak self] _ in self?.stop() }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { [weak self] _, error in
            DispatchQueue.main.async {
                guard let self, self.wanted == wish else { return }
                if error != nil { self.stop(); NSSound.beep(); return }
                self.askWho()
                // Just started, it may not listen yet: ask once more.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if self.wanted == wish { self.askWho() } }
            }
        }
    }

    private func askWho() {
        DistributedNotificationCenter.default().postNotificationName(NuvikoLink.hello, object: nil, userInfo: nil, deliverImmediately: true)
    }

    private func heard(_ info: [AnyHashable: Any]?) {
        guard let wish = wanted else { return }
        stop()
        if Self.features(in: info).contains(wish.feature) {
            DistributedNotificationCenter.default().postNotificationName(wish.message.name, object: wish.message.object, userInfo: nil, deliverImmediately: true)
        } else {
            let alert = NSAlert()
            alert.messageText = L("Ikooniko is open")
            alert.addButton(withTitle: L("OK"))
            NSApp.activate(ignoringOtherApps: true)
            switch wish {
            case .app:
                alert.informativeText = L("This version of Ikooniko cannot open an app from Dockiko yet. Choose the app in Ikooniko, or update Ikooniko in Nuviko.")
                alert.runModal()
            case .group(_, let folder):
                alert.informativeText = L("This version of Ikooniko cannot open a group from Dockiko yet. Update Ikooniko in Nuviko, or show the folder of the group in Finder and drag it to Ikooniko.")
                alert.addButton(withTitle: L("Show in Finder"))
                if alert.runModal() == .alertSecondButtonReturn { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: folder, isDirectory: true)]) }
            }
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
