import AppKit

/// A saved My Dock, for example "Work" or "Free time": the apps, the folders and the look, the same as in a Dock file.
struct DockProfile: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var dock: DockFile
    /// When this profile comes by itself (with "Switch by itself" on).
    var rule = ProfileRule()

    init(name: String, dock: DockFile) {
        (self.name, self.dock) = (name, dock)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID())
        name = c.value(.name, "")
        dock = try c.decode(DockFile.self, forKey: .dock)
        rule = c.value(.rule, ProfileRule())
    }
}

/// Switching between profiles. Pure changes on the settings, so the self-test can check them without a screen.
enum Profiles {
    static let max = 10
    static let maxName = 40

    static func cleanName(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxName))
    }

    /// Keeps My Dock as it is now in a new profile, and makes that the profile in use.
    @discardableResult static func add(_ name: String, in prefs: inout Preferences) -> UUID? {
        let name = cleanName(name)
        guard !name.isEmpty, prefs.profiles.count < max else { return nil }
        keepCurrent(in: &prefs)
        let profile = DockProfile(name: name, dock: DockFile(prefs.myDock))
        prefs.profiles.append(profile)
        prefs.activeProfile = profile.id
        return profile.id
    }

    /// Changes made to My Dock go into the profile in use, so they are still there when you come back to it.
    static func keepCurrent(in prefs: inout Preferences) {
        guard let active = prefs.activeProfile, let index = prefs.profiles.firstIndex(where: { $0.id == active }) else { return }
        prefs.profiles[index].dock = DockFile(prefs.myDock)
    }

    /// Puts another profile in My Dock. Whether My Dock is on, its screen and hiding the real Dock stay as they are.
    static func use(_ id: UUID, in prefs: inout Preferences) {
        guard id != prefs.activeProfile, let profile = prefs.profiles.first(where: { $0.id == id }) else { return }
        keepCurrent(in: &prefs)
        profile.dock.apply(to: &prefs.myDock, keepsIDs: true)
        prefs.activeProfile = id
    }

    static func rename(_ id: UUID, to name: String, in prefs: inout Preferences) {
        let name = cleanName(name)
        guard !name.isEmpty, let index = prefs.profiles.firstIndex(where: { $0.id == id }) else { return }
        prefs.profiles[index].name = name
    }

    /// Only the profile goes; My Dock stays as it is.
    static func remove(_ id: UUID, in prefs: inout Preferences) {
        prefs.profiles.removeAll { $0.id == id }
        if prefs.activeProfile == id { prefs.activeProfile = nil }
        if prefs.otherwiseProfile == id { prefs.otherwiseProfile = nil }
    }

    /// Asks for a name in a small window. Nil when the user cancels.
    static func askName(title: String, button: String, name: String = "", text: String = L("For example Work, Games or Free time.")) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: L("Cancel"))
        let field = NSTextField(string: name)
        field.placeholderString = L("Name of the profile")
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let clean = cleanName(field.stringValue)
        return clean.isEmpty ? nil : clean
    }
}

/// When a profile comes by itself: while one of its apps is in front, or between two times.
struct ProfileRule: Codable, Hashable {
    static let maxApps = 10
    /// Bundle IDs of apps; while one of them is in front, this profile is used.
    var apps: [String] = []
    /// Between these times (minutes after midnight); nil: no time. "From" later than "to" goes over midnight.
    var from: Int?
    var to: Int?
    /// Only Monday to Friday.
    var weekdaysOnly = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        apps = Array(c.value(.apps, [String]()).filter { !$0.isEmpty && $0.count < 200 }.prefix(Self.maxApps))
        let day = 0..<(24 * 60)
        from = c.value(.from, nil as Int?).flatMap { day.contains($0) ? $0 : nil }
        to = c.value(.to, nil as Int?).flatMap { day.contains($0) ? $0 : nil }
        if from == nil || to == nil { (from, to) = (nil, nil) }
        weekdaysOnly = c.value(.weekdaysOnly, false)
    }

    var isEmpty: Bool { apps.isEmpty && from == nil }

    /// Within the time of this rule.
    func fits(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard let from, let to else { return false }
        let parts = calendar.dateComponents([.hour, .minute, .weekday], from: date)
        if weekdaysOnly, let day = parts.weekday, day == 1 || day == 7 { return false }
        let now = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return from <= to ? (now >= from && now < to) : (now >= from || now < to)
    }
}

/// Switches profiles by themselves. Only when the situation changes (another app in front, another time): a profile you
/// chose by hand stays until then. No permission needed: only which app is in front and what time it is.
final class AutoProfiles {
    static let shared = AutoProfiles()
    private var lastWanted: UUID??
    private var observer: Any?
    private var wake: Any?
    private var timer: Timer?
    private var pending: DispatchWorkItem?

    /// Which profile fits now: an app rule first (it is the more precise one), then a time rule, then "otherwise".
    static func wanted(_ prefs: Preferences, front: String?, now: Date, calendar: Calendar = .current) -> UUID? {
        if let front, let byApp = prefs.profiles.first(where: { $0.rule.apps.contains(front) }) { return byApp.id }
        if let byTime = prefs.profiles.first(where: { $0.rule.fits(now, calendar: calendar) }) { return byTime.id }
        return prefs.otherwiseProfile.flatMap { id in prefs.profiles.contains { $0.id == id } ? id : nil }
    }

    func start() {
        guard observer == nil else { return }
        observer = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            self?.soon()
        }
        // Waking up after a night: look at once, not up to a minute later.
        wake = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.check()
        }
        let minute = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.check() }
        minute.tolerance = 10
        timer = minute
        check()
    }

    /// A moment after switching apps, so quickly going through several apps switches once.
    private func soon() {
        pending?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.check() }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: item)
    }

    func check(now: Date = Date()) {
        let settings = AppSettings.shared, prefs = settings.values
        guard prefs.autoProfiles, !prefs.profiles.isEmpty else { lastWanted = nil; return }
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        // Dockiko's own window in front changes nothing: you are choosing something there.
        guard front != Bundle.main.bundleIdentifier else { return }
        let wanted = Self.wanted(prefs, front: front, now: now)
        // Only on a change of situation, so a profile chosen by hand stays.
        guard lastWanted == nil || lastWanted! != wanted else { return }
        lastWanted = .some(wanted)
        if let wanted, wanted != prefs.activeProfile { settings.changeQuietly { Profiles.use(wanted, in: &$0) } }
    }

    /// The switch was turned on or the rules changed: look again from the start.
    func reset() {
        lastWanted = nil
        check()
    }
}
