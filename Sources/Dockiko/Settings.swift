import AppKit
import Combine
import ServiceManagement
import SwiftUI

typealias Local = SwiftUI.State

enum AppInfo {
    static let name = "Dockiko"
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1" }
    /// Tests work in their own folder and never touch the real Dock or the real settings.
    /// Only in a debug build: the version people download never listens to it.
    static var testHome: String? {
        #if DEBUG
        return ProcessInfo.processInfo.environment["DOCKIKO_HOME"]
        #else
        return nil
        #endif
    }
    static var isTest: Bool {
        #if DEBUG
        return testHome != nil || CommandLine.arguments.contains("--self-test")
        #else
        return false
        #endif
    }

    /// Settings live here; Nuviko can clean this folder up when someone removes Dockiko.
    static var home: URL {
        if let own = testHome { return URL(fileURLWithPath: own, isDirectory: true) }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Dockiko", isDirectory: true)
    }
    static var cache: URL {
        if let own = testHome { return URL(fileURLWithPath: own).appendingPathComponent("Cache", isDirectory: true) }
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Dockiko", isDirectory: true)
    }

    /// Opened from the download or from a disk image: then it cannot open at login.
    static var isRunningFromDownload: Bool {
        let path = Bundle.main.bundlePath
        return path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/") || path.contains("/Downloads/")
    }
}

/// Light, dark, or like the Mac.
enum UIAppearance: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return L("Like the Mac")
        case .light: return L("Light")
        case .dark: return L("Dark")
        }
    }
    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

/// Everything Dockiko remembers. Missing values (from an older or a damaged file) get their default.
struct Preferences: Codable, Equatable {
    var language = "system"
    var uiTheme = UITheme.standard
    var uiEffect = UIEffect.theme
    var uiAppearance = UIAppearance.system
    var showsMenuIcon = true
    var knowsBasics = false
    /// Two things to know once My Dock is on: there are two Docks now, and it is only there while Dockiko is open.
    var knowsTwoDocks = false
    var knowsLogin = false
    var checksForUpdates = true
    var myDock = MyDockSettings()
    var search = SearchSettings()
    /// Saved versions of My Dock to switch between, and the one in use.
    var profiles: [DockProfile] = []
    var activeProfile: UUID?
    /// Looks you saved yourself, next to the ready-made ones.
    var myLooks: [DockLook] = []
    /// Calm: no animations and no blur, for older Macs.
    var calm = false
    /// My Dock is locked: nothing is added, removed or moved by accident from the bar itself.
    var dockLocked = false
    /// A shortcut that shows and hides My Dock.
    var myDockKey = MyDockKey.off
    /// Profiles switch by themselves, by their rules.
    var autoProfiles = false
    /// The profile when no rule fits; nil: stay with the one in use.
    var otherwiseProfile: UUID?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Preferences()
        language = c.value(.language, d.language)
        uiTheme = c.value(.uiTheme, d.uiTheme)
        uiEffect = c.value(.uiEffect, d.uiEffect)
        uiAppearance = c.value(.uiAppearance, d.uiAppearance)
        showsMenuIcon = c.value(.showsMenuIcon, d.showsMenuIcon)
        knowsBasics = c.value(.knowsBasics, d.knowsBasics)
        knowsTwoDocks = c.value(.knowsTwoDocks, d.knowsTwoDocks)
        knowsLogin = c.value(.knowsLogin, d.knowsLogin)
        checksForUpdates = c.value(.checksForUpdates, d.checksForUpdates)
        myDock = c.value(.myDock, d.myDock)
        search = c.value(.search, d.search)
        // One profile that cannot be read never takes the others with it.
        profiles = Array(c.value(.profiles, [Lossy<DockProfile>]()).compactMap(\.value).prefix(Profiles.max))
        activeProfile = c.value(.activeProfile, d.activeProfile)
        if let active = activeProfile, !profiles.contains(where: { $0.id == active }) { activeProfile = nil }
        myLooks = Array(c.value(.myLooks, [Lossy<DockLook>]()).compactMap(\.value).prefix(DockLook.maxOwn))
        calm = c.value(.calm, d.calm)
        dockLocked = c.value(.dockLocked, d.dockLocked)
        myDockKey = c.value(.myDockKey, d.myDockKey)
        autoProfiles = c.value(.autoProfiles, d.autoProfiles)
        otherwiseProfile = c.value(.otherwiseProfile, d.otherwiseProfile)
        if let other = otherwiseProfile, !profiles.contains(where: { $0.id == other }) { otherwiseProfile = nil }
    }
}

/// One item of a list that may be damaged: nil instead of failing the whole list.
struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

extension KeyedDecodingContainer {
    /// A value that is missing or cannot be read gives the default, so one bad value never loses all settings.
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T { ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback }
}

/// Keeps the settings and writes them to `settings.json`, a moment after the last change.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var values: Preferences {
        didSet {
            guard values != oldValue else { return }
            if values.language != oldValue.language { Translations.use(values.language) }
            scheduleSave()
        }
    }
    /// The file could not be read; a copy was kept.
    private(set) var isDamaged = false
    static let maxBytes = 5_000_000
    /// Some profiles could not be read and were left out; a copy of the file was kept.
    private(set) var lostProfiles = false
    /// The last save failed: said once, not again for every change.
    private(set) var saveFailed = false
    private(set) var isFirstStart = false
    private var saveItem: DispatchWorkItem?
    let file: URL

    init(file: URL = AppInfo.home.appendingPathComponent("settings.json")) {
        self.file = file
        var loaded = Preferences()
        // A settings file is a few kilobytes; one of many megabytes is not Dockiko's: kept aside, never read whole.
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        if size > Self.maxBytes {
            isDamaged = true
            Self.keepCopy(of: file)
        } else if let data = try? Data(contentsOf: file) {
            if let read = try? JSONDecoder().decode(Preferences.self, from: data) {
                loaded = read
                let raw = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["profiles"] as? [Any]
                if min(raw?.count ?? 0, Profiles.max) > read.profiles.count {
                    lostProfiles = true
                    Self.keepCopy(of: file)
                }
            } else {
                isDamaged = true
                Self.keepCopy(of: file)
            }
        } else {
            isFirstStart = !FileManager.default.fileExists(atPath: file.path)
        }
        values = loaded
        Translations.use(loaded.language)
    }

    /// A change someone makes; it can be undone. `key`: which setting, so a slider that moves is one step.
    func change(_ key: AnyKeyPath? = nil, _ body: (inout Preferences) -> Void) {
        let before = values
        var copy = before
        body(&copy)
        values = copy
        history.note(key, from: before, to: values, at: ProcessInfo.processInfo.systemUptime)
        historyChanged()
    }

    /// A change Dockiko makes by itself: never a step to undo.
    func changeQuietly(_ body: (inout Preferences) -> Void) {
        history.close()
        var copy = values
        body(&copy)
        values = copy
    }

    /// The welcome is seen: from now on the page My Dock shows its settings.
    /// Whoever turned My Dock on there also saw the choice about the Dock of macOS.
    func endWelcome() { if !values.knowsBasics { changeQuietly { $0.knowsBasics = true; if $0.myDock.isOn { $0.knowsTwoDocks = true } } } }

    private var history = SettingsHistory()
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false

    private func historyChanged() {
        if canUndo != history.canUndo { canUndo = history.canUndo }
        if canRedo != history.canRedo { canRedo = history.canRedo }
    }

    func undo() {
        if let new = history.undo(values) { values = new }
        historyChanged()
    }

    func redo() {
        if let new = history.redo(values) { values = new }
        historyChanged()
    }

    private func scheduleSave() {
        saveItem?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: item)
    }

    func saveNow() {
        saveItem?.cancel()
        saveItem = nil
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(values).write(to: file, options: .atomic)
            saveFailed = false
        } catch {
            NSLog("Dockiko: settings could not be saved: \(error.localizedDescription)")
            if !saveFailed {
                saveFailed = true
                let text = L("Dockiko could not save your settings, so a change may be gone after a restart. (%@)", error.localizedDescription)
                DispatchQueue.main.async { ViewState.shared.message = text }
            }
        }
    }

    /// A damaged file is never thrown away: it stays next to the new one.
    static func keepCopy(of file: URL) {
        let folder = file.deletingLastPathComponent(), base = file.deletingPathExtension().lastPathComponent
        for number in 1...99 {
            let copy = folder.appendingPathComponent("\(base)-damaged-\(number).json")
            if !FileManager.default.fileExists(atPath: copy.path) {
                try? FileManager.default.copyItem(at: file, to: copy)
                return
            }
        }
    }

    var isDutch: Bool { values.language == "nl" || (values.language == "system" && NuvikoFamily.isDutchMac) }
}

/// Open Dockiko when you log in.
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns an error text, or nil when it worked.
    @discardableResult static func set(_ on: Bool) -> String? {
        guard !AppInfo.isTest else { return nil }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return L("Opening at login could not be changed: %@", error.localizedDescription)
        }
    }
}

/// A copy of the settings every day, the last few days, only on this Mac. A change you regret can be put back.
enum Backups {
    static let keep = 7
    static var folder: URL { AppInfo.home.appendingPathComponent("Backups", isDirectory: true) }

    static func name(for date: Date) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        return "settings-\(format.string(from: date)).json"
    }

    /// Today's copy, when there is none yet. Only a file that can be read: a damaged one is never kept as a backup.
    static func makeIfNeeded(from file: URL, in folder: URL = folder, now: Date = Date()) {
        let target = folder.appendingPathComponent(name(for: now))
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard !FileManager.default.fileExists(atPath: target.path), size > 0, size <= AppSettings.maxBytes,
              let data = try? Data(contentsOf: file), (try? JSONDecoder().decode(Preferences.self, from: data)) != nil else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: target, options: .atomic)
        tidy(folder)
    }

    /// Only the newest few stay.
    static func tidy(_ folder: URL = folder) {
        for old in list(in: folder).dropFirst(keep) { try? FileManager.default.removeItem(at: old.url) }
    }

    /// The copies, newest first, with the day they were made.
    static func list(in folder: URL = folder) -> [(date: Date, url: URL)] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix("settings-") && $0.pathExtension == "json" }
            .map { (date: (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast, url: $0) }
            .sorted { $0.url.lastPathComponent > $1.url.lastPathComponent }
    }

    /// The settings of a copy, or nil when it cannot be read.
    static func read(_ url: URL) -> Preferences? {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        guard size <= AppSettings.maxBytes, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Preferences.self, from: data)
    }

    /// The copy in the place of the settings of now. How the real Dock was before My Dock hid it is never taken
    /// from the copy: only the settings of now know that, so the real Dock always comes back as it really was.
    static func restore(_ old: Preferences, into prefs: inout Preferences) {
        let (knows, twoDocks, login) = (prefs.knowsBasics, prefs.knowsTwoDocks, prefs.knowsLogin)
        let (before, oldBefore) = (prefs.myDock.realHidingBefore, prefs.myDock.oldAutohideBefore)
        prefs = old
        (prefs.knowsBasics, prefs.knowsTwoDocks, prefs.knowsLogin) = (knows, twoDocks, login)
        (prefs.myDock.realHidingBefore, prefs.myDock.oldAutohideBefore) = (before, oldBefore)
    }

    /// Puts a copy back after asking. Whether the welcome was seen stays as it is now.
    static func askRestore(_ url: URL, date: Date) {
        let alert = NSAlert()
        alert.messageText = L("Put back the settings of %@?", date.formatted(date: .long, time: .omitted))
        alert.informativeText = L("Your settings of now are replaced: My Dock, profiles, looks and the search bar. Settings of the Dock of macOS stay as they are.")
        alert.addButton(withTitle: L("Put back"))
        alert.addButton(withTitle: L("Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard let old = read(url) else {
            ViewState.shared.message = L("This copy could not be read.")
            return
        }
        AppSettings.shared.change { restore(old, into: &$0) }
        ViewState.shared.message = L("Your settings of %@ are back.", date.formatted(date: .long, time: .omitted))
    }
}
