import AppKit
import Combine

/// Every group in My Dock has one real folder on the Mac: `Groups/<id of the group>/<its name>/` in Dockiko's own folder.
/// An icon on that folder (from Ikooniko, or Get Info in Finder) is the icon of the group. The folder itself stays empty:
/// what is in the group is in the settings.
///
/// Only real folders, never links; a folder with something in it that is not Dockiko's is never removed.
struct GroupFolders {
    static let maxName = 60
    /// What macOS keeps in a folder with an icon of its own.
    static let iconFile = "Icon\r"
    let root: URL

    /// A name that is safe as a folder: no `/` or `:`, no line breaks, no dot in front, not too long for the disk.
    static func safeName(_ name: String) -> String {
        let plain = String(String.UnicodeScalarView(name.unicodeScalars.map { scalar in
            "/:".unicodeScalars.contains(scalar) || CharacterSet.controlCharacters.contains(scalar) || CharacterSet.newlines.contains(scalar) ? " " : scalar
        }))
        var safe = String(plain.drop { $0 == "." || $0.isWhitespace }.prefix(maxName))
        // The disk counts bytes, not letters: one letter can be a pile of accents.
        while safe.decomposedStringWithCanonicalMapping.utf8.count > 240 { safe.removeLast() }
        safe = safe.trimmingCharacters(in: .whitespaces)
        return safe.isEmpty ? L("Group") : safe
    }

    /// A folder itself, not a link to one.
    private static func isRealFolder(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
    }

    private func home(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString, isDirectory: true) }

    /// The folder of a group, whatever its name is now. The one with an icon wins, if someone made a second one.
    func folder(of id: UUID) -> URL? {
        let home = home(id)
        guard Self.isRealFolder(root), Self.isRealFolder(home) else { return nil }
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: home.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
        let folders = names.map { home.appendingPathComponent($0, isDirectory: true) }.filter(Self.isRealFolder)
        return folders.first(where: Self.hasIcon) ?? folders.first
    }

    static func hasIcon(_ folder: URL) -> Bool {
        var info = stat()
        return lstat(folder.appendingPathComponent(iconFile).path, &info) == 0 && info.st_mode & S_IFMT == S_IFREG
    }

    /// Makes the folder of a group, or gives it its new name; the icon goes along. Nil when that cannot be done.
    @discardableResult func keep(_ id: UUID, name: String) -> URL? {
        let files = FileManager.default, home = home(id)
        try? files.createDirectory(at: root, withIntermediateDirectories: true)
        guard Self.isRealFolder(root) else { return nil }
        if !files.fileExists(atPath: home.path) { try? files.createDirectory(at: home, withIntermediateDirectories: false) }
        guard Self.isRealFolder(home) else { return nil }
        let wanted = home.appendingPathComponent(Self.safeName(name), isDirectory: true)
        guard let now = folder(of: id) else {
            try? files.createDirectory(at: wanted, withIntermediateDirectories: false)
            return folder(of: id)
        }
        if now.lastPathComponent == wanted.lastPathComponent { return now }
        // Never over something else with that name. The same folder with other capitals is fine: that is a new name too.
        var there = stat(), own = stat()
        if lstat(wanted.path, &there) == 0, lstat(now.path, &own) != 0 || there.st_ino != own.st_ino { return now }
        return rename(now.path, wanted.path) == 0 ? wanted : now
    }

    /// Every group named in a settings file. Nil when the file is there but cannot be read: then nobody knows.
    static func ids(in file: URL) -> Set<String>? {
        guard let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size <= AppSettings.maxBytes,
              let data = try? Data(contentsOf: file), let all = try? JSONSerialization.jsonObject(with: data) else { return nil }
        var found = Set<String>()
        // Every id anywhere, also in a part this version cannot read.
        func look(_ value: Any) {
            if let text = value as? String, let id = UUID(uuidString: text) { found.insert(id.uuidString) }
            else if let list = value as? [Any] { list.forEach(look) }
            else if let part = value as? [String: Any] { part.values.forEach(look) }
        }
        look(all)
        return found
    }

    /// Removes the folders of groups that are nowhere any more: not in My Dock, a profile, or a copy of the settings.
    /// One file that cannot be read, and everything stays. Gives how many went.
    @discardableResult func clean(keeping used: Set<UUID>, files: [URL]) -> Int {
        guard Self.isRealFolder(root) else { return 0 }
        var known = Set(used.map(\.uuidString))
        for file in files {
            guard let ids = Self.ids(in: file) else { return 0 }
            known.formUnion(ids)
        }
        var gone = 0
        for name in (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [] {
            // Only what Dockiko made itself: a folder with an id as its name.
            guard let id = UUID(uuidString: name), id.uuidString == name, !known.contains(name), Self.isRealFolder(home(id)) else { continue }
            if removeEmpty(home(id)) { gone += 1 }
        }
        return gone
    }

    /// Only when there is nothing in it but the icon and what Finder leaves behind.
    private func removeEmpty(_ home: URL) -> Bool {
        let files = FileManager.default, own: Set = [Self.iconFile, ".DS_Store"]
        guard let inside = try? files.contentsOfDirectory(atPath: home.path) else { return false }
        let folders = inside.filter { $0 != ".DS_Store" }.map { home.appendingPathComponent($0, isDirectory: true) }
        guard folders.allSatisfy({ Self.isRealFolder($0) && Set((try? files.contentsOfDirectory(atPath: $0.path)) ?? ["?"]).isSubset(of: own) }) else { return false }
        // unlink and rmdir: they never take a folder that still has something in it.
        for folder in folders {
            for name in own { unlink(folder.appendingPathComponent(name).path) }
            guard rmdir(folder.path) == 0 else { return false }
        }
        unlink(home.appendingPathComponent(".DS_Store").path)
        return rmdir(home.path) == 0
    }
}

/// Keeps the folders of the groups in step with My Dock, and knows which groups have an icon of their own.
final class GroupIcons: ObservableObject {
    static let shared = GroupIcons()
    /// The folders of the groups in My Dock now.
    private(set) var folders: [UUID: String] = [:]
    /// Only those with an icon of their own.
    @Published private(set) var icons: [UUID: String] = [:]
    private let store = GroupFolders(root: AppInfo.home.appendingPathComponent("Groups", isDirectory: true))
    /// The disk, never on the main thread, and one thing at a time.
    private let queue = DispatchQueue(label: "io.github.catelixs.dockiko.groups", qos: .utility)
    private var subscription: AnyCancellable?

    private struct Group: Hashable { let id: UUID, name: String }
    private static func groups(_ prefs: Preferences) -> [Group] {
        var seen = Set<UUID>()
        return prefs.myDock.entries.filter { $0.isFolder && seen.insert($0.id).inserted }.map { Group(id: $0.id, name: $0.name) }
    }

    func start() {
        guard subscription == nil else { return }
        let settings = AppSettings.shared, prefs = settings.values
        // Settings or profiles that were not read well: a group may still come back, so nothing is removed.
        if !settings.isDamaged, !settings.lostProfiles {
            let used = Set((prefs.myDock.entries + prefs.profiles.flatMap(\.dock.entries)).map(\.id)), store = store, home = AppInfo.home
            queue.async {
                func json(_ folder: URL) -> [URL] {
                    ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" }
                }
                store.clean(keeping: used, files: json(home) + json(Backups.folder))
            }
        }
        // While you type a name, the folder waits until you are done.
        subscription = settings.$values.map(Self.groups).removeDuplicates()
            .debounce(for: .seconds(0.5), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.keep($0) }
    }

    private func keep(_ groups: [Group], then: (() -> Void)? = nil) {
        guard subscription != nil else { return }
        queue.async { [store] in
            var folders: [UUID: String] = [:]
            for group in groups { folders[group.id] = store.keep(group.id, name: group.name)?.path }
            self.found(folders, then)
        }
    }

    /// An icon changed: look again which folders have one.
    func look() {
        guard subscription != nil else { return }
        // The groups as they are now, not the ones found before: a new one may be on its way to the disk.
        let ids = Self.groups(AppSettings.shared.values).map(\.id)
        queue.async { [store] in
            var folders: [UUID: String] = [:]
            for id in ids { folders[id] = store.folder(of: id)?.path }
            self.found(folders)
        }
    }

    /// On the disk queue: what is there now.
    private func found(_ folders: [UUID: String], _ then: (() -> Void)? = nil) {
        let icons = folders.filter { GroupFolders.hasIcon(URL(fileURLWithPath: $0.value, isDirectory: true)) }
        DispatchQueue.main.async {
            let isNew = self.folders != folders
            self.folders = folders
            if self.icons != icons { self.icons = icons }
            // My Dock watches these folders too, for a new icon.
            if isNew { MyDock.shared.rebuild() }
            then?()
        }
    }

    /// The folder of a group, made first when it is not there yet; nil when that cannot be done.
    func folder(of id: UUID, _ body: @escaping (String?) -> Void) {
        keep(Self.groups(AppSettings.shared.values)) { body(self.folders[id]) }
    }
}
