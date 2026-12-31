import AppKit
import SwiftUI

/// Notices when an app gets another icon (from Ikooniko, or Get Info in Finder), so My Dock, the window and the search
/// bar show the new one at once instead of the one they kept.
///
/// Two ways, so it also works with an Ikooniko that does not tell yet, or with another tool:
/// - Ikooniko posts `io.github.catelixs.ikooniko.icons` (without paths or other values) when it is done;
/// - Dockiko watches the folders of the apps in My Dock: a new icon changes the folder (`Icon\r`, its Finder information, its date).
final class IconWatch: ObservableObject {
    static let shared = IconWatch()
    static let ikooniko = Notification.Name("io.github.catelixs.ikooniko.icons")
    /// A watched folder per app; enough for a full Dock, and never an endless number of open files.
    static let maxWatched = 150

    /// Goes up each time icons were forgotten: views that show icons draw them again.
    @Published private(set) var turn = 0
    private var sources: [String: DispatchSourceFileSystemObject] = [:]
    private var pending: DispatchWorkItem?
    private var lastNote = Date.distantPast
    private var isStarted = false
    private var looks: [NSKeyValueObservation] = []

    var watched: Set<String> { Set(sources.keys) }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        // Light, dark or tinted icons: macOS draws the icons of apps in another way.
        looks = [NSApplication.shared.observe(\.effectiveAppearance) { [weak self] _, _ in DispatchQueue.main.async { self?.changed() } },
                 UserDefaults.standard.observe(\.AppleIconAppearanceTheme) { [weak self] _, _ in DispatchQueue.main.async { self?.changed() } }]
        // Any program can post this, also a thousand times a second: it only ever makes Dockiko look again, at most once a second.
        DistributedNotificationCenter.default().addObserver(forName: Self.ikooniko, object: nil, queue: .main, using: { [weak self] _ in
            guard let self, Date().timeIntervalSince(self.lastNote) > 1 else { return }
            self.lastNote = Date()
            self.changed()
        })
    }

    /// Watches exactly these app folders (the ones My Dock shows now).
    func watch(_ paths: Set<String>) {
        for (path, source) in sources where !paths.contains(path) {
            source.cancel()
            sources[path] = nil
        }
        for path in paths.sorted() where sources[path] == nil && sources.count < Self.maxWatched {
            let file = open(path, O_EVTONLY)
            guard file >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: file, eventMask: [.write, .attrib, .rename, .delete], queue: .main)
            source.setEventHandler { [weak self, weak source] in
                guard let self, let source else { return }
                // Moved or removed: the next look at My Dock watches it again where it is now.
                if !source.data.isDisjoint(with: [.rename, .delete]) {
                    source.cancel()
                    if self.sources[path] === source { self.sources[path] = nil }
                }
                self.changed()
            }
            source.setCancelHandler { close(file) }
            sources[path] = source
            source.resume()
        }
    }

    /// Forgets the kept icons and draws again, once for a burst of changes (setting an icon touches a folder several times).
    func changed() {
        pending?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            Apps.forgetIcons()
            SearchIcons.forget()
            TrashPicture.forget()
            GroupIcons.shared.look()
            self.turn &+= 1
            MyDock.shared.rebuild()
        }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: item)
    }
}

private extension UserDefaults {
    /// How macOS 26 and later draw the icons of apps (System Settings, Appearance).
    @objc dynamic var AppleIconAppearanceTheme: String? { string(forKey: "AppleIconAppearanceTheme") }
}

/// The icon of an app, drawn again when it changes.
struct AppIcon: View {
    let path: String
    /// In a list, at most 64 points big: quicker to draw the first time.
    var small = false
    @ObservedObject private var watch = IconWatch.shared

    var body: some View {
        Image(nsImage: Apps.icon(path, small: small)).resizable().interpolation(.high).id(watch.turn)
    }
}
