import AppKit
import SwiftUI

// "Search the settings" (⌘F): type a word, and go straight to the part of the window where it is.

struct SettingsPlace: Identifiable, Equatable {
    let id: String
    let tab: AppTab
    /// The card on the page; nil: the top of the page.
    let anchor: String?
    let title: String
    /// Other words people may type, in English and Dutch. Never shown, so not translated.
    let words: [String]

    static var all: [SettingsPlace] {
        [SettingsPlace(id: "choices", tab: .realDock, anchor: "choices", title: L("Ready-made choices"), words: ["preset", "quick", "small", "big", "default", "snel", "klein", "groot", "standaard", "keuzes"]),
         SettingsPlace(id: "size", tab: .realDock, anchor: "size", title: L("Size and place"), words: ["size", "magnification", "magnify", "position", "left", "right", "bottom", "grootte", "vergroting", "plek", "links", "rechts", "onder"]),
         SettingsPlace(id: "hiding", tab: .realDock, anchor: "hiding", title: L("Hiding"), words: ["hide", "autohide", "delay", "speed", "verbergen", "wachten", "snelheid"]),
         SettingsPlace(id: "windows", tab: .realDock, anchor: "windows", title: L("Apps and windows"), words: ["minimise", "minimize", "effect", "recent", "bounce", "klein maken", "recente", "stuiteren", "genie"]),
         SettingsPlace(id: "spaces", tab: .realDock, anchor: "spaces", title: L("Empty spaces"), words: ["spacer", "space", "gap", "lege ruimte", "ruimte", "tussenruimte"]),
         SettingsPlace(id: "old", tab: .realDock, anchor: "choices", title: L("Back to your old Dock"), words: ["restore", "undo", "old", "terug", "oude", "herstel"]),
         SettingsPlace(id: "looks", tab: .myDock, anchor: "looks", title: L("Ready-made looks"), words: ["look", "gif", "picture", "plaatje", "bolletje", "mark", "style", "preset", "save look", "stijl", "looks", "bewaren", "candy", "ocean", "oceaan", "snoepje"]),
         SettingsPlace(id: "theme", tab: .myDock, anchor: "theme", title: L("Theme"), words: ["colour", "color", "match", "wallpaper", "own", "kleur", "achtergrond", "eigen", "thema", "glass", "tint", "glas", "macos"]),
         SettingsPlace(id: "edit", tab: .myDock, anchor: "edit", title: L("Edit My Dock"), words: ["apps", "folder", "add", "order", "import", "file", "lock", "label", "space", "group", "icon", "map", "toevoegen", "volgorde", "bestand", "vergrendel", "groep", "icoon", "ruimte", "tidy", "sort", "clean", "trash", "finder", "favourite", "downloads", "opruimen", "ordenen", "sorteren", "prullenmand", "favoriete", "mappen"]),
         SettingsPlace(id: "profiles", tab: .myDock, anchor: "profiles", title: L("Profiles"), words: ["profile", "work", "games", "switch", "automatic", "time", "profiel", "werk", "wisselen", "vanzelf", "automatisch", "tijd"]),
         SettingsPlace(id: "shape", tab: .myDock, anchor: "shape", title: L("Size of the icons"), words: ["size", "big", "names", "corner", "round", "spacing", "room", "see-through", "transparent", "opacity", "dot", "mark", "heart", "sparkle", "rainbow", "glow", "grootte", "groot", "klein", "namen", "hoek", "rond", "ruimte", "doorzichtig", "stip", "puntje", "hartje", "sterretje", "regenboog", "licht", "lijn", "open apps"]),
         SettingsPlace(id: "look", tab: .myDock, anchor: "look", title: L("Behaviour"), words: ["place", "screen", "every screen", "effect", "bounce", "plek", "scherm", "elk scherm", "stuiteren", "mouse", "hover", "animation", "wave", "tilt", "muis", "animatie", "golf", "kantelen"]),
         SettingsPlace(id: "hide", tab: .myDock, anchor: "hide", title: L("Hide My Dock automatically"), words: ["hide", "real dock", "shortcut", "lock", "open apps", "verbergen", "echte dock", "sneltoets", "vergrendel"]),
         SettingsPlace(id: "movement", tab: .myDock, anchor: "movement", title: L("Movement"), words: ["ease", "elastic", "spring", "easing", "duration", "beweging", "elastisch", "veer", "stuiter", "duur"]),
         SettingsPlace(id: "more", tab: .myDock, anchor: "more", title: L("More to change"), words: ["blur", "edge", "border", "shadow", "vervaging", "rand", "schaduw"]),
         SettingsPlace(id: "shortcut", tab: .search, anchor: "shortcut", title: L("Shortcut"), words: ["hotkey", "key", "space", "sneltoets", "toets", "spatie"]),
         SettingsPlace(id: "finds", tab: .search, anchor: "finds", title: L("What it finds"), words: ["files", "folders", "recent", "bestanden", "mappen", "zoeken"]),
         SettingsPlace(id: "spotlight", tab: .search, anchor: "spotlight", title: L("And Spotlight itself?"), words: ["spotlight"]),
         SettingsPlace(id: "commandspace", tab: .search, anchor: "commandspace", title: L("Use ⌘ Space for Dockiko"), words: ["command", "cmd", "⌘", "spotlight"]),
         SettingsPlace(id: "general", tab: .settings, anchor: "general", title: L("General"), words: ["language", "login", "menu bar", "calm", "older", "battery", "taal", "inloggen", "menubalk", "rustig", "oude mac", "batterij", "english", "nederlands"]),
         SettingsPlace(id: "style", tab: .settings, anchor: "style", title: L("App style"), words: ["window", "dark", "light", "theme", "venster", "donker", "licht", "thema"]),
         SettingsPlace(id: "backups", tab: .settings, anchor: "backups", title: L("Backups"), words: ["backup", "copy", "restore", "reservekopie", "kopie", "terugzetten"]),
         SettingsPlace(id: "updates", tab: .settings, anchor: "updates", title: L("Updates"), words: ["version", "update", "versie", "bijwerken", "nieuw"]),
         SettingsPlace(id: "about", tab: .settings, anchor: "about", title: L("About Dockiko"), words: ["problem", "coffee", "folder", "about", "probleem", "koffie", "map", "over"])]
    }

    /// The places that fit the words typed, best first: a title that starts with it, then a title with it, then other words.
    static func find(_ text: String, in places: [SettingsPlace] = all) -> [SettingsPlace] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().prefix(60)
        guard !query.isEmpty else { return [] }
        func score(_ place: SettingsPlace) -> Int? {
            let title = place.title.lowercased()
            if title.hasPrefix(query) { return 0 }
            if title.contains(query) || place.tab.title.lowercased().hasPrefix(query) { return 1 }
            if place.words.contains(where: { $0.hasPrefix(query) }) { return 2 }
            if query.count >= 3, place.words.contains(where: { $0.contains(query) }) { return 3 }
            return nil
        }
        return places.compactMap { place in score(place).map { (place, $0) } }
            .sorted { $0.1 < $1.1 }
            .prefix(8).map(\.0)
    }
}

/// The field at the top of the window, with the places it found below it.
struct SettingsSearchField: View {
    @ObservedObject var state: ViewState
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
            TextField(L("Search"), text: $text)
                .textFieldStyle(.plain)
                .focused($focused)
                .accessibilityLabel(L("Search the settings"))
                .onSubmit { if let first = SettingsPlace.find(text).first { go(first) } }
                .onExitCommand { text = ""; focused = false }
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
                    .buttonStyle(.plain).accessibilityLabel(L("Clear"))
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .frame(minWidth: 44, maxWidth: 210)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
        .background {
            // ⌘F puts the cursor in the field, as in every Mac app.
            Button("") { focused = true }.keyboardShortcut("f", modifiers: .command).opacity(0).allowsHitTesting(false)
        }
        .help(L("Search the settings (⌘F)"))
    }

    private func go(_ place: SettingsPlace) {
        state.show(place.tab, at: place.anchor)
        text = ""
        focused = false
    }
}

/// The list of places under the field.
struct SettingsSearchResults: View {
    @ObservedObject var state: ViewState
    @Binding var text: String

    var body: some View {
        let found = SettingsPlace.find(text)
        if !text.trimmingCharacters(in: .whitespaces).isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                if found.isEmpty {
                    Text(L("Nothing found. Try another word.")).font(.callout).foregroundColor(.secondary).padding(10)
                }
                ForEach(found) { place in
                    Button {
                        state.show(place.tab, at: place.anchor)
                        text = ""
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: place.tab.symbol).frame(width: 18).foregroundColor(.secondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(place.title).font(.system(size: 13, weight: .medium))
                                Text(place.tab.title).font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(6)
            .frame(width: 300)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.regularMaterial))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
            .shadow(color: .black.opacity(0.2), radius: 14, y: 6)
            .padding(.trailing, 20).padding(.top, 50)
        }
    }
}
