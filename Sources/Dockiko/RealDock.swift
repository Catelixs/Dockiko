import AppKit
import Combine

// The real Dock of macOS, changed only through its own settings (the same ones as `defaults write com.apple.dock`)
// and a restart of the Dock. No hacks, nothing that needs System Integrity Protection turned off.
// Before the first change, a copy of all Dock settings is kept; "Back to my old Dock" puts them back.

enum DockEdge: String, Codable, CaseIterable, Identifiable {
    case left, bottom, right
    var id: String { rawValue }
    var title: String {
        switch self {
        case .left: return L("Left")
        case .bottom: return L("Bottom")
        case .right: return L("Right")
        }
    }
}

enum MinimizeEffect: String, CaseIterable, Identifiable {
    case genie, scale
    var id: String { rawValue }
    var title: String { self == .genie ? L("Genie") : L("Scale") }
}

/// The settings of the real Dock that Dockiko can change.
/// How the real Dock hides: auto-hide, and the wait before it comes up (nil: the key is not there, as macOS has it).
struct RealHiding: Codable, Equatable {
    var autohide: Bool
    var delay: Double?
    /// "Put windows into their app's icon" (nil: the key is not there). Only touched when `keepsMinimize` is true:
    /// hiding kept by an older version never knew it, and then it is left as it is.
    var minimizeIntoApp: Bool? = nil
    var keepsMinimize = false

    init(autohide: Bool, delay: Double?, minimizeIntoApp: Bool? = nil, keepsMinimize: Bool = false) {
        (self.autohide, self.delay, self.minimizeIntoApp, self.keepsMinimize) = (autohide, delay, minimizeIntoApp, keepsMinimize)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        autohide = c.value(.autohide, false)
        // Only "before" is ever stored: a wait that is no number, below zero or My Dock's own long one is not
        // how the Dock was, and putting it back would leave the Dock hidden. Then macOS's normal wait.
        delay = c.value(.delay, nil as Double?).flatMap { $0.isFinite && $0 >= 0 && $0 < 100 ? $0 : nil }
        minimizeIntoApp = c.value(.minimizeIntoApp, nil as Bool?)
        keepsMinimize = c.value(.keepsMinimize, false)
    }

    /// While My Dock takes its place: hidden, and a wait so long that it never comes up by itself at the edge.
    /// Only a setting macOS has itself; ⌥⌘D (auto-hide off) always brings the real Dock back.
    /// A window made small then goes into its app's icon in My Dock, not into the hidden Dock: clicking the app brings it back.
    static let forMyDock = RealHiding(autohide: true, delay: 1000, minimizeIntoApp: true, keepsMinimize: true)

    /// A wait this long is Dockiko's own hiding, never how the Dock was before.
    var isForMyDock: Bool { (delay ?? 0) >= 100 }

    /// The Dock already hides as wanted: only what the wish touches counts.
    func fits(_ wanted: RealHiding) -> Bool {
        autohide == wanted.autohide && delay == wanted.delay && (!wanted.keepsMinimize || minimizeIntoApp == wanted.minimizeIntoApp)
    }
}

struct RealDockValues: Equatable {
    var size = 48.0
    var magnifies = false
    var magnifiedSize = 80.0
    var edge = DockEdge.bottom
    var autohide = false
    /// Seconds before the Dock comes up.
    var hideDelay = 0.5
    /// 1 is the normal speed of macOS; 0 is at once.
    var hideDuration = 1.0
    var minimizeEffect = MinimizeEffect.genie
    var showsRecents = true
    var minimizeIntoApp = false
    var bouncesOnOpen = true

    static let sizes = 16.0...128.0

    /// How the Dock hides: while My Dock hides it, only My Dock changes these.
    static let hidingKeys = ["autohide", "autohide-delay", "autohide-time-modifier", "minimize-to-application"]

    /// Every key Dockiko may ever write. "Back to my old Dock" puts exactly these back.
    static let keys = ["tilesize", "magnification", "largesize", "orientation", "autohide", "autohide-delay",
                       "autohide-time-modifier", "mineffect", "show-recents", "minimize-to-application", "launchanim"]

    /// The values as the Dock stores them.
    var stored: [String: Any] {
        ["tilesize": Int(size.rounded()), "magnification": magnifies, "largesize": Int(magnifiedSize.rounded()), "orientation": edge.rawValue,
         "autohide": autohide, "autohide-delay": (hideDelay * 100).rounded() / 100, "autohide-time-modifier": (hideDuration * 100).rounded() / 100,
         "mineffect": minimizeEffect.rawValue, "show-recents": showsRecents, "minimize-to-application": minimizeIntoApp, "launchanim": bouncesOnOpen]
    }

    init() {}

    /// Reads what the Dock has; a value that is missing or odd keeps the default of macOS.
    init(_ read: (String) -> Any?) {
        func number(_ key: String, _ range: ClosedRange<Double>) -> Double? {
            guard let value = (read(key) as? NSNumber)?.doubleValue, value.isFinite else { return nil }
            return min(max(value, range.lowerBound), range.upperBound)
        }
        func flag(_ key: String) -> Bool? { (read(key) as? NSNumber)?.boolValue }
        size = number("tilesize", Self.sizes) ?? size
        magnifies = flag("magnification") ?? magnifies
        magnifiedSize = number("largesize", Self.sizes) ?? magnifiedSize
        edge = (read("orientation") as? String).flatMap(DockEdge.init) ?? edge
        autohide = flag("autohide") ?? autohide
        // My Dock's own hiding waits 1000 s: that is no wait anyone chose, so the page shows the normal one.
        if let wait = (read("autohide-delay") as? NSNumber)?.doubleValue, wait.isFinite, (0...5).contains(wait) { hideDelay = wait }
        hideDuration = number("autohide-time-modifier", 0...5) ?? hideDuration
        minimizeEffect = (read("mineffect") as? String).flatMap(MinimizeEffect.init) ?? minimizeEffect
        showsRecents = flag("show-recents") ?? showsRecents
        minimizeIntoApp = flag("minimize-to-application") ?? minimizeIntoApp
        bouncesOnOpen = flag("launchanim") ?? bouncesOnOpen
    }

    /// Only what is different, so nothing else of the Dock is touched.
    func changes(from old: RealDockValues) -> [String: Any] {
        let new = stored, before = old.stored
        return new.filter { key, value in !(before[key].map { ($0 as AnyObject).isEqual(value) } ?? false) }
    }
}

/// Ready-made choices for the real Dock. The place on the screen, your apps and the spaces between them stay as they are.
enum DockChoice: String, CaseIterable, Identifiable {
    case smallAndQuick, outOfTheWay, bigAndClear, likeMacOS
    var id: String { rawValue }

    var title: String {
        switch self {
        case .smallAndQuick: return L("Small and quick")
        case .outOfTheWay: return L("Out of the way")
        case .bigAndClear: return L("Big and clear")
        case .likeMacOS: return L("Like macOS")
        }
    }

    var text: String {
        switch self {
        case .smallAndQuick: return L("Small icons, no animations when apps open.")
        case .outOfTheWay: return L("Hides by itself and is back at once.")
        case .bigAndClear: return L("Big icons that are easy to see and click.")
        case .likeMacOS: return L("How macOS sets the Dock itself.")
        }
    }

    func values(from now: RealDockValues) -> RealDockValues {
        var new = now
        switch self {
        case .smallAndQuick:
            (new.size, new.magnifies, new.autohide, new.minimizeEffect, new.showsRecents, new.bouncesOnOpen) = (36, false, false, .scale, false, false)
        case .outOfTheWay:
            (new.autohide, new.hideDelay, new.hideDuration) = (true, 0, 0.3)
        case .bigAndClear:
            (new.size, new.magnifies, new.autohide, new.bouncesOnOpen) = (80, false, false, true)
        case .likeMacOS:
            new = RealDockValues()
            new.edge = now.edge
        }
        return new
    }
}

/// Reads and writes the preferences of one domain: the Dock, or a test domain in the self-test.
struct PreferenceDomain {
    let name: String

    func sync() { CFPreferencesAppSynchronize(name as CFString) }
    func read(_ key: String) -> Any? { CFPreferencesCopyAppValue(key as CFString, name as CFString) }
    func write(_ key: String, _ value: Any?) { CFPreferencesSetAppValue(key as CFString, value as CFPropertyList?, name as CFString) }

    /// The apps and spacers on the left part of the Dock.
    var persistentApps: [[String: Any]] {
        get { read("persistent-apps") as? [[String: Any]] ?? [] }
        nonmutating set { write("persistent-apps", newValue) }
    }

    static func isSpacer(_ tile: [String: Any]) -> Bool {
        let type = tile["tile-type"] as? String
        return type == "spacer-tile" || type == "small-spacer-tile"
    }

    /// The apps in the Dock, in their order, for a first My Dock.
    var appsInDock: [String] {
        persistentApps.compactMap { tile in
            guard let data = tile["tile-data"] as? [String: Any], let file = data["file-data"] as? [String: Any],
                  let link = file["_CFURLString"] as? String else { return nil }
            let url = link.hasPrefix("file://") ? URL(string: link) : URL(fileURLWithPath: link)
            guard let path = url?.path, path.hasSuffix(".app") else { return nil }
            return path.hasSuffix("/") ? String(path.dropLast()) : path
        }
    }
}

final class RealDock: ObservableObject {
    static let shared = RealDock()

    /// What the Dock has now.
    @Published private(set) var current = RealDockValues()
    /// What you are choosing; applied with one button.
    @Published var draft = RealDockValues()
    @Published private(set) var spacers = 0
    @Published private(set) var backupDate: Date?
    @Published var message: String?
    /// My Dock hides this Dock now: its hiding belongs to My Dock, and Apply leaves it alone.
    @Published var myDockHides = false
    /// The Dock is restarting; a second restart would only make it flicker.
    @Published private(set) var isBusy = false

    let domain: PreferenceDomain
    let backupFile: URL
    /// Runs when the Dock is back after a restart.
    var whenBack: () -> Void = {}
    /// Restarts the Dock so it reads its settings again. The self-test only counts.
    private let restart: () -> Void

    init(domain: PreferenceDomain = PreferenceDomain(name: "com.apple.dock"),
         backupFile: URL = AppInfo.home.appendingPathComponent("Original Dock.plist"),
         restart: (() -> Void)? = nil) {
        self.domain = domain
        self.backupFile = backupFile
        self.restart = restart ?? {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            task.arguments = ["Dock"]
            try? task.run()
            task.waitUntilExit()
        }
        reload()
    }

    var hasChanges: Bool { draft != current }

    /// Reads the Dock again, for when something else changed it.
    func reload() {
        domain.sync()
        let read = RealDockValues { self.domain.read($0) }
        let wasEditing = hasChanges
        current = read
        if !wasEditing { draft = read }
        spacers = domain.persistentApps.filter(PreferenceDomain.isSpacer).count
        backupDate = (try? backupFile.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    /// Keeps a copy of all Dock settings, once: the copy of how it was before Dockiko.
    @discardableResult func keepOriginal() -> Bool {
        if FileManager.default.fileExists(atPath: backupFile.path) { return true }
        do {
            try FileManager.default.createDirectory(at: backupFile.deletingLastPathComponent(), withIntermediateDirectories: true)
            domain.sync()
            var all: [String: Any] = [:]
            for key in RealDockValues.keys + ["persistent-apps"] { if let value = domain.read(key) { all[key] = value } }
            // Also the full domain, as `defaults export` would write it, for a person who wants to look.
            if let full = CFPreferencesCopyMultiple(nil, domain.name as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String: Any] {
                all["dockiko-full-copy"] = full
            }
            all["dockiko-made"] = Date()
            let data = try PropertyListSerialization.data(fromPropertyList: all, format: .xml, options: 0)
            try data.write(to: backupFile, options: .atomic)
            backupDate = Date()
            return true
        } catch {
            message = L("Dockiko could not keep a copy of your Dock settings, so it changed nothing. (%@)", error.localizedDescription)
            return false
        }
    }

    /// Writes what changed and restarts the Dock once.
    func apply() {
        guard hasChanges, !isBusy else { return }
        var changes = draft.changes(from: current)
        if myDockHides { for key in RealDockValues.hidingKeys { changes[key] = nil } }
        // A slider moved by less than one step: the Dock would restart for nothing.
        guard !changes.isEmpty else { draft = current; return }
        guard keepOriginal() else { return }
        for (key, value) in changes { domain.write(key, value) }
        finish()
    }

    /// The values before a ready-made choice, and what that choice made of them.
    private var beforeChoice: (old: RealDockValues, new: RealDockValues)?

    /// A ready-made choice, at once: one click, no Apply.
    func use(_ choice: DockChoice) {
        guard !isBusy, !myDockHides else { return }
        let old = current, new = choice.values(from: current)
        draft = new
        guard !new.changes(from: old).isEmpty else { draft = current; return }
        guard keepOriginal() else { draft = current; return }
        beforeChoice = (old, new)
        apply()
    }

    /// While My Dock takes the place of this Dock: asks first, brings this Dock back, and then uses the choice.
    func askToShow(_ choice: DockChoice) {
        let alert = NSAlert()
        alert.messageText = L("Show the Dock of macOS again, with “%@”?", choice.title)
        alert.informativeText = L("My Dock takes its place now, so you would not see this choice. My Dock stays; you can hide the Dock of macOS again at My Dock › Place.")
        alert.addButton(withTitle: L("Show"))
        alert.addButton(withTitle: L("Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        AppSettings.shared.change { $0.myDock.hidesRealDock = false }
        useWhenShown(choice)
    }

    /// Waits until this Dock is really back (it restarts for that), a few seconds at most.
    func useWhenShown(_ choice: DockChoice, tries: Int = 30) {
        let isBack = !myDockHides && !isBusy && (AppInfo.isTest || MyDock.shared.pendingWish == nil)
        if isBack { return use(choice) }
        guard tries > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.useWhenShown(choice, tries: tries - 1) }
    }

    /// Only while the Dock is still as the choice made it, so nothing you changed afterwards is lost.
    var canUndoChoice: Bool { !myDockHides && beforeChoice.map { $0.new.changes(from: current).isEmpty } ?? false }

    func undoChoice() {
        guard !isBusy, canUndoChoice, let old = beforeChoice?.old else { return }
        beforeChoice = nil
        draft = old
        apply()
    }

    /// How the real Dock hides right now, read again from macOS.
    var hiding: RealHiding {
        domain.sync()
        return RealHiding(autohide: (domain.read("autohide") as? NSNumber)?.boolValue ?? false,
                          delay: (domain.read("autohide-delay") as? NSNumber)?.doubleValue,
                          minimizeIntoApp: (domain.read("minimize-to-application") as? NSNumber)?.boolValue, keepsMinimize: true)
    }

    /// Changes the hiding right away, for My Dock ("hide the real Dock").
    func set(_ wanted: RealHiding) {
        // The Dock is still restarting: ask again when it is back, or the two restarts would collide.
        guard !isBusy else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.set(wanted) }
            return
        }
        // What the Dock has right now, not what was read before: twice in a row would restart the Dock twice.
        guard !hiding.fits(wanted), keepOriginal() else { return }
        write(wanted)
        finish()
    }

    /// Dockiko quits while it hides the real Dock: the real Dock comes back at once, or it would stay hidden.
    func putBack(_ wanted: RealHiding) {
        guard !hiding.fits(wanted) else { return }
        write(wanted)
        domain.sync()
        restart()
    }

    private func write(_ wanted: RealHiding) {
        domain.write("autohide", wanted.autohide)
        domain.write("autohide-delay", wanted.delay)
        if wanted.keepsMinimize { domain.write("minimize-to-application", wanted.minimizeIntoApp) }
    }

    /// More spaces than this only fill the Dock with nothing.
    static let maxSpacers = 20

    func addSpacer(small: Bool) {
        guard !isBusy, spacers < Self.maxSpacers, keepOriginal() else { return }
        var apps = domain.persistentApps
        apps.append(["tile-data": [String: Any](), "tile-type": small ? "small-spacer-tile" : "spacer-tile"])
        domain.persistentApps = apps
        finish()
    }

    func removeSpacers() {
        guard !isBusy, spacers > 0, keepOriginal() else { return }
        domain.persistentApps = domain.persistentApps.filter { !PreferenceDomain.isSpacer($0) }
        finish()
    }

    /// Puts back every setting Dockiko may change, as it was in the copy. Apps you added or moved stay; only
    /// spacers that were not there before go away.
    func restoreOriginal() {
        guard !isBusy else { return }
        guard let data = try? Data(contentsOf: backupFile),
              let old = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            message = L("There is no copy of your old Dock yet. Dockiko makes one before its first change.")
            return
        }
        for key in RealDockValues.keys { domain.write(key, old[key]) }
        let spacersBefore = (old["persistent-apps"] as? [[String: Any]] ?? []).filter(PreferenceDomain.isSpacer).count
        var apps = domain.persistentApps, extra = apps.filter(PreferenceDomain.isSpacer).count - spacersBefore
        while extra > 0, let last = apps.lastIndex(where: PreferenceDomain.isSpacer) {
            apps.remove(at: last)
            extra -= 1
        }
        domain.persistentApps = apps
        finish(discardDraft: true)
        message = L("Your old Dock is back.")
    }

    private func finish(discardDraft: Bool = false) {
        domain.sync()
        isBusy = true
        let restart = self.restart
        let done = {
            self.isBusy = false
            self.draft = RealDockValues { self.domain.read($0) }
            self.reload()
            self.draft = self.current
            self.whenBack()
        }
        // The self-test has no run loop: there everything happens at once.
        if AppInfo.isTest {
            restart()
            done()
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            restart()
            // The Dock needs a moment to come back; a second restart before that would only make it flicker.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: done)
        }
    }
}
