import AppKit
import CoreServices

// Favourite folders in My Dock (such as Downloads) and the recent files of an app. Everything is read on this Mac only.
// For Desktop, Documents and Downloads macOS itself asks once whether Dockiko may look there: Dockiko never asks to turn
// anything off, and works on without them.

enum Places {
    /// Never more items in one menu: a folder with thousands of files would make a menu nobody can use.
    static let maxItems = 60

    /// An absolute path without tricks, or nil.
    static func clean(_ path: String) -> String? {
        guard path.hasPrefix("/"), path.count < 1024, !path.split(separator: "/").contains(where: { $0 == ".." }) else { return nil }
        return (path as NSString).standardizingPath
    }

    /// A folder that exists, and not an app or another package.
    static func isFolder(_ path: String) -> Bool {
        var folder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &folder), folder.boolValue else { return false }
        return !NSWorkspace.shared.isFilePackage(atPath: path)
    }

    /// The folders people want most, when they exist.
    static var suggestions: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return ["Downloads", "Documents", "Desktop"].map { home.appendingPathComponent($0).path } + ["/Applications"]
    }

    /// What is in a folder: newest first, without hidden files, at most `maxItems`. Nil when Dockiko may not look there.
    static func items(in folder: String, limit: Int = maxItems) -> (items: [URL], more: Bool)? {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .addedToDirectoryDateKey]
        guard let all = try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: keys,
                                                                     options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return nil }
        func date(_ url: URL) -> Date {
            let values = try? url.resourceValues(forKeys: Set(keys))
            return values?.addedToDirectoryDate ?? values?.contentModificationDate ?? .distantPast
        }
        let sorted = all.map { ($0, date($0)) }.sorted { $0.1 > $1.1 }.map(\.0)
        return (Array(sorted.prefix(limit)), sorted.count > limit)
    }

    /// The menu of a favourite folder, at the mouse. Folders inside open as their own menu when you point at them.
    static func showMenu(_ folder: String) {
        let menu = NSMenu()
        fill(menu, with: folder)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private static let builder = SubmenuBuilder()

    static func fill(_ menu: NSMenu, with folder: String) {
        menu.addItem(MenuAction.item(L("Open in Finder")) { NSWorkspace.shared.open(URL(fileURLWithPath: folder)) })
        menu.addItem(.separator())
        guard let found = items(in: folder) else {
            let item = NSMenuItem(title: L("Dockiko may not look in this folder. You can allow it in System Settings → Privacy & Security → Files and Folders."), action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
            return
        }
        if found.items.isEmpty {
            let item = NSMenuItem(title: L("This folder is empty."), action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        for url in found.items {
            let path = url.path
            let icon = NSWorkspace.shared.icon(forFile: path).copy() as? NSImage
            icon?.size = NSSize(width: 18, height: 18)
            if isFolder(path) {
                // Pointing at it opens what is in it; a click opens it in Finder.
                let item = MenuAction.item(FileManager.default.displayName(atPath: path)) { NSWorkspace.shared.open(url) }
                let sub = NSMenu()
                sub.delegate = builder
                sub.identifier = NSUserInterfaceItemIdentifier(path)
                item.submenu = sub
                item.image = icon
                menu.addItem(item)
            } else {
                let item = MenuAction.item(FileManager.default.displayName(atPath: path)) { NSWorkspace.shared.open(url) }
                item.image = icon
                menu.addItem(item)
            }
        }
        if found.more {
            menu.addItem(.separator())
            menu.addItem(MenuAction.item(L("Show all in Finder…")) { NSWorkspace.shared.open(URL(fileURLWithPath: folder)) })
        }
    }

    /// Fills a submenu only when it opens, so a deep folder costs nothing until you look.
    final class SubmenuBuilder: NSObject, NSMenuDelegate {
        func menuNeedsUpdate(_ menu: NSMenu) {
            guard menu.items.isEmpty, let path = menu.identifier?.rawValue else { return }
            Places.fill(menu, with: path)
        }
    }
}

/// The files you used lately of the kinds an app opens, from macOS's own index (Spotlight). Asked in the background
/// when the mouse comes to the app, so the right-click menu is ready at once; kept a short while.
final class RecentFiles {
    static let shared = RecentFiles()
    static let shown = 10
    private var kept: [String: (date: Date, files: [URL])] = [:]
    private var busy: Set<String> = []
    private let queue = DispatchQueue(label: "Dockiko.recent", qos: .utility)

    /// What is known now for an app; empty until the first look.
    func files(for app: String) -> [URL] { kept[app]?.files ?? [] }

    /// Looks again when the last look is older than half a minute. Call on the main thread.
    func refresh(_ app: String) {
        if let old = kept[app], Date().timeIntervalSince(old.date) < 30 { return }
        guard !busy.contains(app) else { return }
        busy.insert(app)
        let types = Self.types(of: app)
        queue.async {
            let found = Self.search(types: types)
            DispatchQueue.main.async {
                self.busy.remove(app)
                if self.kept.count > 60 { self.kept.removeAll() }
                self.kept[app] = (Date(), found)
            }
        }
    }

    /// The kinds of documents an app says it opens. Too general kinds (any file, any data) say nothing and are left out.
    static func types(of app: String) -> [String] {
        let info = Bundle(path: app)?.infoDictionary
        let documents = info?["CFBundleDocumentTypes"] as? [[String: Any]] ?? []
        let general: Set<String> = ["public.data", "public.item", "public.content", "public.folder", "public.directory", "com.apple.package", "public.composite-content"]
        var seen = Set<String>()
        return documents.flatMap { $0["LSItemContentTypes"] as? [String] ?? [] }
            .filter { isSafeType($0) && !general.contains($0) && seen.insert($0).inserted }
            .prefix(30).map { $0 }
    }

    /// A kind name only has letters, digits, dots and dashes: nothing that could change the question to Spotlight.
    static func isSafeType(_ type: String) -> Bool {
        !type.isEmpty && type.count < 100 && type.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-") }
    }

    /// The question to Spotlight: used in the last month, and of one of these kinds.
    static func query(types: [String]) -> String? {
        guard !types.isEmpty else { return nil }
        let kinds = types.map { "kMDItemContentTypeTree == \"\($0)\"" }.joined(separator: " || ")
        return "kMDItemLastUsedDate >= $time.today(-30) && (\(kinds))"
    }

    /// Asks Spotlight, only in the home folder, and gives the newest few that still exist.
    static func search(types: [String]) -> [URL] {
        guard let text = query(types: types), let query = MDQueryCreate(kCFAllocatorDefault, text as CFString, nil, nil) else { return [] }
        MDQuerySetSearchScope(query, [kMDQueryScopeHome] as CFArray, 0)
        MDQuerySetMaxCount(query, 200)
        guard MDQueryExecute(query, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return [] }
        var found: [(URL, Date)] = []
        for index in 0..<MDQueryGetResultCount(query) {
            guard let raw = MDQueryGetResultAtIndex(query, index) else { continue }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String, !path.contains("/Library/"),
                  let used = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date else { continue }
            found.append((URL(fileURLWithPath: path), used))
        }
        return found.sorted { $0.1 > $1.1 }.map(\.0).filter { FileManager.default.fileExists(atPath: $0.path) }.prefix(shown).map { $0 }
    }
}
