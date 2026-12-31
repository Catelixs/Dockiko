import AppKit
import SwiftUI

// The Trash in My Dock (it can go anywhere there, unlike in the real Dock), and "Tidy up my Dock":
// you tick the apps you want to keep, and Dockiko puts them in order by itself.

/// The Trash of this Mac. Throwing away goes through Finder's own Trash, so "Put Back" in Finder works as always.
enum Trash {
    static var url: URL? { try? FileManager.default.url(for: .trashDirectory, in: .userDomainMask, appropriateFor: nil, create: false) }

    static func open() {
        guard let url else { NSSound.beep(); return }
        NSWorkspace.shared.open(url)
    }

    /// Only files and folders someone can throw away: never a whole disk, the home folder, or a part of macOS itself.
    static func mayThrowAway(_ url: URL) -> Bool {
        guard url.isFileURL else { return false }
        // The disk of a Mac does not care about capitals, so neither does this check.
        let path = url.standardizedFileURL.path.lowercased()
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path.lowercased()
        let kept: Set<String> = ["/", home, "/system", "/applications", "/users", "/library", "/volumes", "/private", "/usr", "/bin", "/sbin", "/etc", "/var", "/opt", "/cores"]
        guard !kept.contains(path), !path.hasPrefix("/system/") else { return false }
        if (try? url.resourceValues(forKeys: [.isVolumeKey]))?.isVolume == true { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// Files dropped on the Trash in My Dock go to the Trash, as in the real Dock.
    static func throwAway(_ urls: [URL]) {
        let allowed = Array(urls.filter(mayThrowAway).prefix(50))
        guard !allowed.isEmpty else { NSSound.beep(); return }
        NSWorkspace.shared.recycle(allowed) { _, error in
            DispatchQueue.main.async {
                if error != nil { NSSound.beep() }
                TrashState.shared.refresh()
            }
        }
    }
}

/// Empty or full, for the icon. macOS may not let Dockiko look inside the Trash: then it shows as empty.
final class TrashState: ObservableObject {
    static let shared = TrashState()
    @Published private(set) var isFull = false

    func refresh() {
        DispatchQueue.global(qos: .utility).async {
            let items = Trash.url.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
            let full = items.contains { $0 != ".DS_Store" && $0 != ".localized" }
            DispatchQueue.main.async { if full != self.isFull { self.isFull = full } }
        }
    }
}

struct TrashIcon: View {
    @ObservedObject private var state = TrashState.shared

    var body: some View {
        Image(nsImage: NSImage(named: state.isFull ? NSImage.trashFullName : NSImage.trashEmptyName) ?? NSImage())
            .resizable().interpolation(.high)
            .onAppear { state.refresh() }
    }
}

/// The kind of app, to put apps that belong together next to each other.
enum AppKind: Int, CaseIterable, Comparable {
    case internet, contact, work, creative, fun, tools, other
    static func < (a: AppKind, b: AppKind) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .internet: return L("Internet")
        case .contact: return L("Mail and chat")
        case .work: return L("Work")
        case .creative: return L("Creative")
        case .fun: return L("Fun")
        case .tools: return L("Tools")
        case .other: return L("Other")
        }
    }

    /// Well-known apps that say nothing or something too general about themselves.
    private static let known: [String: AppKind] = [
        "com.apple.Safari": .internet, "com.google.Chrome": .internet, "org.mozilla.firefox": .internet, "com.microsoft.edgemac": .internet,
        "company.thebrowser.Browser": .internet, "com.brave.Browser": .internet, "com.operasoftware.Opera": .internet, "com.vivaldi.Vivaldi": .internet,
        "com.apple.mail": .contact, "com.apple.MobileSMS": .contact, "com.apple.FaceTime": .contact, "com.apple.AddressBook": .contact,
        "com.tinyspeck.slackmacgap": .contact, "net.whatsapp.WhatsApp": .contact, "desktop.WhatsApp": .contact, "com.hnc.Discord": .contact,
        "us.zoom.xos": .contact, "com.microsoft.teams2": .contact, "com.microsoft.Outlook": .contact, "ru.keepcoder.Telegram": .contact,
        "org.whispersystems.signal-desktop": .contact,
        "com.apple.iCal": .work, "com.apple.reminders": .work, "com.apple.Notes": .work, "com.apple.Pages": .work, "com.apple.Numbers": .work,
        "com.apple.Keynote": .work, "com.apple.iWork.Pages": .work, "com.apple.iWork.Numbers": .work, "com.apple.iWork.Keynote": .work,
        "com.microsoft.Word": .work, "com.microsoft.Excel": .work, "com.microsoft.Powerpoint": .work,
        "com.apple.Photos": .creative, "com.apple.garageband10": .creative, "com.apple.iMovieApp": .creative, "com.figma.Desktop": .creative,
        "com.apple.Music": .fun, "com.apple.TV": .fun, "com.apple.podcasts": .fun, "com.spotify.client": .fun, "com.apple.Chess": .fun,
        "com.apple.calculator": .tools, "com.apple.Preview": .work, "com.apple.TextEdit": .work, "com.apple.freeform": .work,
        "com.apple.Maps": .internet, "com.apple.weather": .internet, "com.apple.news": .internet, "com.apple.stocks": .internet,
        "com.apple.PhotoBooth": .fun, "com.apple.iBooksX": .fun, "com.apple.Home": .tools, "com.apple.findmy": .tools,
        "com.apple.VoiceMemos": .tools, "com.apple.clock": .tools, "com.apple.Passwords": .tools, "com.apple.DiskUtility": .tools,
        "com.apple.Image_Capture": .tools, "com.apple.ScreenSharing": .tools, "com.apple.shortcuts": .tools, "com.apple.Console": .tools,
        "com.apple.systempreferences": .tools, "com.apple.ActivityMonitor": .tools, "com.apple.Terminal": .tools, "com.apple.AppStore": .tools,
    ]

    /// What the app says about itself (its category), with a few well-known apps by name.
    static func of(_ path: String) -> AppKind {
        let info = Bundle(path: path)?.infoDictionary ?? [:]
        let id = info["CFBundleIdentifier"] as? String ?? ""
        let category = info["LSApplicationCategoryType"] as? String ?? ""
        let schemes = (info["CFBundleURLTypes"] as? [[String: Any]] ?? []).flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        return of(id: id, category: category, opensWeb: schemes.contains("http") && schemes.contains("https"))
    }

    /// `opensWeb`: it can be the browser of the Mac. Many browsers call themselves "productivity".
    static func of(id: String, category: String, opensWeb: Bool = false) -> AppKind {
        if let kind = known[id] { return kind }
        if opensWeb && !category.hasSuffix("developer-tools") && !category.hasSuffix("utilities") { return .internet }
        if id.hasPrefix("io.github.catelixs.") || id.hasPrefix("com.adobe.") && id.contains("Installer") { return .tools }
        if id.hasPrefix("com.adobe.") { return .creative }
        let c = category.lowercased().replacingOccurrences(of: "public.app-category.", with: "")
        switch c {
        case "developer-tools", "utilities": return .tools
        case "productivity", "business", "finance", "reference", "education", "medical": return .work
        case "graphics-design", "photography", "video": return .creative
        case "social-networking": return .contact
        case "news", "weather": return .internet
        case "music", "entertainment", "sports", "lifestyle", "travel", "kids", "healthcare-fitness": return .fun
        default: return c.hasPrefix("games") || c.hasSuffix("-games") ? .fun : .other
        }
    }
}

/// How "Tidy up" puts things in order.
enum TidyOrder: String, CaseIterable, Identifiable {
    case kinds, kindsQuiet, name
    var id: String { rawValue }
    var title: String {
        switch self {
        case .kinds: return L("By kind, with names")
        case .kindsQuiet: return L("By kind")
        case .name: return L("By name")
        }
    }
}

enum Tidy {
    static let finder = "/System/Library/CoreServices/Finder.app"

    /// My Dock in order: Finder first, then the apps (by kind or by name), then folders, the Trash at the end.
    /// Only what is in `keep` stays; the old spaces and labels make room for new ones.
    static func tidied(_ entries: [DockEntry], keep: Set<UUID>, order: TidyOrder, kind: (String) -> AppKind = AppKind.of) -> [DockEntry] {
        let kept = entries.filter { $0.space == nil && keep.contains($0.id) }
        let finderEntry = kept.first { $0.path == finder }
        let apps = kept.filter { $0.path != nil && $0.path != finder }
        let folders = kept.filter { $0.isFolder || $0.place != nil }
        let trash = kept.filter(\.isTrash).prefix(1)
        func byName(_ a: DockEntry, _ b: DockEntry) -> Bool { a.title.localizedStandardCompare(b.title) == .orderedAscending }
        var out = finderEntry.map { [$0] } ?? []
        switch order {
        case .name:
            out += apps.sorted(by: byName)
            if !folders.isEmpty && !out.isEmpty { out.append(.spacer(.space)) }
        case .kinds, .kindsQuiet:
            let groups = Dictionary(grouping: apps) { kind($0.path ?? "") }.sorted { $0.key < $1.key }
            let named = order == .kinds && groups.count + (folders.isEmpty ? 0 : 1) > 1
            for (index, group) in groups.enumerated() {
                if named { out.append(.spacer(.label, group.key.title)) } else if index > 0 { out.append(.spacer(.line)) }
                out += group.value.sorted(by: byName)
            }
            if !folders.isEmpty {
                if named { out.append(.spacer(.label, L("Folders"))) } else if !out.isEmpty { out.append(.spacer(.line)) }
            }
        }
        out += folders
        out += trash
        return Array(out.prefix(MyDockSettings.maxEntries))
    }
}

extension MyDock {
    /// Puts My Dock in order; "Put back" brings the old order back.
    func tidy(keep: Set<UUID>, order: TidyOrder) {
        let old = options.entries
        let kinds = Dictionary(old.compactMap(\.path).map { ($0, AppKind.of($0)) }, uniquingKeysWith: { a, _ in a })
        let new = Tidy.tidied(old, keep: keep, order: order) { kinds[$0] ?? .other }
        guard new != old else { return }
        forgetRemovedOnSwitch()
        beforeTidy = old
        tidiedTo = new
        settings.change { $0.myDock.entries = new }
    }

    func undoTidy() {
        forgetRemovedOnSwitch()
        guard canUndoTidy, let old = beforeTidy else { (beforeTidy, tidiedTo) = (nil, nil); return }
        (beforeTidy, tidiedTo) = (nil, nil)
        settings.change { $0.myDock.entries = old }
    }

    /// Something to tick: before My Dock was ever on, that is the apps of the real Dock (My Dock itself stays off).
    @discardableResult static func readyToTidy() -> Bool {
        if !AppSettings.shared.values.myDock.isFilled { AppSettings.shared.change { fill(&$0.myDock) } }
        return !AppSettings.shared.values.myDock.entries.isEmpty
    }

    /// Opens the window on My Dock with "Tidy up my Dock" (from the right-click menu and the search bar).
    static func showTidy() {
        let ready = readyToTidy()
        AppDelegate.shared?.openWindow(tab: .myDock)
        // Emptied by hand: the page itself shows how to add apps.
        guard ready else { return ViewState.shared.show(.myDock, .apps) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { ViewState.shared.showsTidy = true }
    }
}

/// "Tidy up my Dock": tick what stays, choose an order, see it, and Dockiko does the rest.
struct TidySheet: View {
    @ObservedObject var settings: AppSettings
    @Binding var isShown: Bool
    /// What you untick. Remembered this way round, so something added meanwhile stays.
    @Local private var leftOut: Set<UUID> = []
    @Local private var order = TidyOrder.kinds
    @Local private var kinds: [String: AppKind] = [:]

    private var items: [DockEntry] { settings.values.myDock.entries.filter { $0.space == nil } }
    private var keep: Set<UUID> { Set(items.map(\.id)).subtracting(leftOut) }

    var body: some View {
        let result = Tidy.tidied(settings.values.myDock.entries, keep: keep, order: order) { kinds[$0] ?? .other }
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Tidy up my Dock")).familyHeading(20)
            Text(L("Tick what you want to keep. Dockiko puts it in order for you: Finder first, then groups such as Internet, Work and Fun, folders after that, and the Trash at the end. What you leave out only goes out of My Dock; it stays on your Mac."))
                .font(.callout).foregroundColor(.quiet).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(L("All")) { leftOut = [] }.explained(L("Ticks everything."))
                Button(L("None")) { leftOut = Set(items.map(\.id)) }.explained(L("Unticks everything."))
                Spacer()
                Text(L("%@ of %@ stay", "\(items.filter { keep.contains($0.id) }.count)", "\(items.count)")).font(.callout).foregroundColor(.quiet)
            }
            List(items) { entry in
                Toggle(isOn: Binding(get: { keep.contains(entry.id) }, set: { on in if on { leftOut.remove(entry.id) } else { leftOut.insert(entry.id) } })) {
                    HStack(spacing: 10) {
                        Group {
                            if entry.isTrash { TrashIcon() }
                            else if let path = entry.path ?? entry.place { AppIcon(path: path) }
                            else { FolderIcon(entry: entry, side: 24, dark: false) }
                        }
                        .frame(width: 24, height: 24)
                        Text(entry.title)
                        Spacer()
                        Text(entry.path == Tidy.finder ? L("Always first") : entry.path.map { (kinds[$0] ?? .other).title } ?? (entry.isTrash ? L("Always last") : L("Folders")))
                            .font(.caption).foregroundColor(.quiet)
                    }
                }
                .toggleStyle(.checkbox)
            }
            .frame(height: 250)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            Picker(L("Order"), selection: $order) {
                ForEach(TidyOrder.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).explained(L("How Dockiko puts your apps in order."))
            Text(L("This is how My Dock will look:")).font(.callout)
            TidiedDock(settings: settings, entries: result)
            HStack {
                Text(L("You can put it back afterwards with one click.")).font(.caption).foregroundColor(.quiet)
                Spacer()
                Button(L("Cancel")) { isShown = false }.keyboardShortcut(.cancelAction)
                Button(L("Tidy up")) {
                    MyDock.shared.tidy(keep: keep, order: order)
                    isShown = false
                }
                .keyboardShortcut(.defaultAction).buttonStyle(.familyMain)
                .explained(L("Puts My Dock in this order. You can put it back afterwards."))
                .disabled(result == settings.values.myDock.entries)
            }
        }
        .padding(22)
        .frame(width: 600)
        .onAppear {
            kinds = Dictionary(items.compactMap(\.path).map { ($0, AppKind.of($0)) }, uniquingKeysWith: { a, _ in a })
        }
    }
}
