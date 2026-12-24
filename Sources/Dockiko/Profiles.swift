import AppKit

/// A saved My Dock, for example "Work" or "Free time": the apps, the folders and the look, the same as in a Dock file.
struct DockProfile: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var dock: DockFile

    init(name: String, dock: DockFile) {
        (self.name, self.dock) = (name, dock)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID())
        name = c.value(.name, "")
        dock = try c.decode(DockFile.self, forKey: .dock)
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
        profile.dock.apply(to: &prefs.myDock)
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
