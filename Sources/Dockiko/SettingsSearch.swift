import AppKit
import SwiftUI

// "Search the settings" (⌘F): type a word, and go straight to that one setting.

struct SettingsPlace: Identifiable, Equatable {
    let id: String
    let tab: AppTab
    /// The part of the page; nil: a page without parts, or the pop-up with profiles.
    let section: AppSection?
    /// The words of the row or card itself: that one lights up.
    let title: String
    /// Other words people may type, in English and Dutch. Never shown, so not translated.
    let words: [String]
    /// A setting that is only there after another choice: this one lights up as long as it is not.
    var near: String?
    /// Behind "More" on its page: that opens first.
    var more: AppMore? {
        switch id {
        case "shadow", "edge", "edgecolour", "blur": return .bar
        case "movement", "duration", "strength": return .movement
        case "spaces": return .windows
        case "backups": return .settings
        default: return nil
        }
    }

    static var all: [SettingsPlace] {
        [SettingsPlace(id: "looks", tab: .myDock, section: .style, title: L("Ready-made looks"), words: ["look", "preset", "save look", "stijl", "looks", "bewaren", "candy", "ocean", "oceaan", "snoepje", "uiterlijk", "style"]),
         SettingsPlace(id: "theme", tab: .myDock, section: .bar, title: L("Theme"), words: ["colour", "color", "kleur", "thema", "night", "sun", "nacht", "zon", "bar", "balk", "achtergrond"]),
         SettingsPlace(id: "match", tab: .myDock, section: .bar, title: L("Change along with the wallpaper"), words: ["match", "wallpaper", "achtergrond", "find match", "bureaublad"], near: L("Theme")),
         SettingsPlace(id: "own", tab: .myDock, section: .bar, title: L("Your own colours"), words: ["own", "colour", "color", "eigen", "kleur", "gradient", "verloop"], near: L("Theme")),
         SettingsPlace(id: "glass", tab: .myDock, section: .bar, title: L("Kind of glass"), words: ["glass", "liquid", "macos", "glas", "vloeibaar", "clear", "helder"], near: L("Theme")),
         SettingsPlace(id: "tint", tab: .myDock, section: .bar, title: L("Colour in the glass"), words: ["tint", "colour", "color", "kleur", "glass", "glas"], near: L("Theme")),
         SettingsPlace(id: "round", tab: .myDock, section: .bar, title: L("Round corners"), words: ["corner", "round", "hoek", "hoeken", "rond"]),
         SettingsPlace(id: "opacity", tab: .myDock, section: .bar, title: L("See-through"), words: ["transparent", "opacity", "doorzichtig", "doorschijnend"], near: L("Theme")),
         SettingsPlace(id: "standard", tab: .myDock, section: .bar, title: L("Back to the standard"), words: ["reset", "default", "normal", "undo", "standaard", "normaal", "terugzetten", "herstel"]),
         SettingsPlace(id: "shadow", tab: .myDock, section: .bar, title: L("Shadow"), words: ["schaduw"]),
         SettingsPlace(id: "edge", tab: .myDock, section: .bar, title: L("Edge"), words: ["border", "line", "rand", "lijn"]),
         SettingsPlace(id: "edgecolour", tab: .myDock, section: .bar, title: L("Colour of the edge"), words: ["border", "colour", "color", "rand", "kleur"], near: L("Edge")),
         SettingsPlace(id: "blur", tab: .myDock, section: .bar, title: L("Blur what is behind it"), words: ["blur", "vervaging", "wazig"], near: L("Theme")),
         SettingsPlace(id: "iconsize", tab: .myDock, section: .icons, title: L("Size of the icons"), words: ["size", "big", "small", "grootte", "groot", "klein"]),
         SettingsPlace(id: "spacing", tab: .myDock, section: .icons, title: L("Room between the icons"), words: ["spacing", "space", "gap", "ruimte", "afstand"]),
         SettingsPlace(id: "names", tab: .myDock, section: .icons, title: L("Names under the icons"), words: ["names", "label", "namen", "naam"]),
         SettingsPlace(id: "trash", tab: .myDock, section: .icons, title: L("How full the Trash is"), words: ["bin", "trash", "full", "level", "bak", "prullenbak", "vol", "leeg"]),
         SettingsPlace(id: "marks", tab: .myDock, section: .icons, title: L("Under open apps"), words: ["dot", "mark", "heart", "sparkle", "rainbow", "glow", "gif", "picture", "stip", "puntje", "bolletje", "hartje", "sterretje", "regenboog", "licht", "lijn", "plaatje", "open apps"]),
         SettingsPlace(id: "mouse", tab: .myDock, section: .movement, title: L("Under the mouse"), words: ["mouse", "hover", "magnify", "wave", "tilt", "rise", "muis", "groter", "golf", "kantelen", "vergroting", "effect"]),
         SettingsPlace(id: "open", tab: .myDock, section: .movement, title: L("When an app opens"), words: ["bounce", "jump", "wiggle", "pop", "stuiteren", "springen", "wiebelen", "effect"]),
         SettingsPlace(id: "movement", tab: .myDock, section: .movement, title: L("How it moves"), words: ["movement", "animation", "ease", "elastic", "spring", "easing", "beweging", "animatie", "elastisch", "veer", "bouncing"]),
         SettingsPlace(id: "duration", tab: .myDock, section: .movement, title: L("How long"), words: ["duration", "speed", "duur", "snelheid", "tijd"], near: L("How it moves")),
         SettingsPlace(id: "strength", tab: .myDock, section: .movement, title: L("How strong"), words: ["strength", "sterkte", "kracht"], near: L("How it moves")),
         SettingsPlace(id: "edit", tab: .myDock, section: .apps, title: L("Edit My Dock"), words: ["apps", "drag", "move", "slepen", "verplaatsen", "volgorde", "change icon", "ander icoon", "groep", "folder", "delete", "remove", "trash", "verwijderen", "weghalen", "prullenmand", "add", "order", "import", "file", "label", "space", "group", "icon", "map", "toevoegen", "volgorde", "bestand", "groep", "icoon", "ruimte", "tidy", "sort", "clean", "trash", "finder", "favourite", "downloads", "opruimen", "ordenen", "sorteren", "prullenmand", "favoriete", "mappen"]),
         SettingsPlace(id: "place", tab: .myDock, section: .place, title: L("Place on the screen"), words: ["place", "position", "left", "right", "bottom", "plek", "links", "rechts", "onder", "side", "kant"]),
         SettingsPlace(id: "screens", tab: .myDock, section: .place, title: L("On every screen"), words: ["screen", "monitor", "display", "scherm", "schermen", "elk scherm"], near: L("Place on the screen")),
         SettingsPlace(id: "hide", tab: .myDock, section: .place, title: L("Hide My Dock automatically"), words: ["hide", "autohide", "verbergen", "vanzelf"]),
         SettingsPlace(id: "hidereal", tab: .myDock, section: .place, title: L("Hide the Dock of macOS"), words: ["hide", "real dock", "replace", "verbergen", "echte dock", "vervangen", "two docks", "twee docks", "double", "dubbel", "instead"]),
         SettingsPlace(id: "running", tab: .myDock, section: .apps, title: L("Also show open apps"), words: ["open apps", "running", "actieve"]),
         SettingsPlace(id: "lock", tab: .myDock, section: .place, title: L("Lock My Dock"), words: ["lock", "vergrendel", "vast"]),
         SettingsPlace(id: "key", tab: .myDock, section: .place, title: L("Shortcut to show or hide My Dock"), words: ["shortcut", "hotkey", "key", "sneltoets", "toets"]),
         SettingsPlace(id: "profiles", tab: .myDock, section: nil, title: L("Profiles"), words: ["profile", "work", "games", "switch", "automatic", "time", "profiel", "werk", "wisselen", "vanzelf", "automatisch", "tijd"]),
         SettingsPlace(id: "choices", tab: .realDock, section: .size, title: L("Ready-made choices"), words: ["preset", "quick", "small", "big", "default", "snel", "klein", "groot", "standaard", "keuzes"]),
         SettingsPlace(id: "old", tab: .realDock, section: nil, title: L("Back to my old Dock"), words: ["restore", "undo", "old", "terug", "oude", "herstel", "reset", "uninstall", "stop", "stoppen"]),
         SettingsPlace(id: "realsize", tab: .realDock, section: .size, title: L("Size of the icons"), words: ["size", "big", "small", "grootte", "groot", "klein"]),
         SettingsPlace(id: "realmouse", tab: .realDock, section: .size, title: L("Make icons bigger under the mouse"), words: ["magnification", "magnify", "mouse", "vergroting", "muis", "groter"]),
         SettingsPlace(id: "realbig", tab: .realDock, section: .size, title: L("How big"), words: ["magnification", "vergroting"], near: L("Make icons bigger under the mouse")),
         SettingsPlace(id: "realplace", tab: .realDock, section: .size, title: L("Place on the screen"), words: ["position", "left", "right", "bottom", "plek", "links", "rechts", "onder"]),
         SettingsPlace(id: "hiding", tab: .realDock, section: .hiding, title: L("Hide the Dock by itself"), words: ["hiding", "hide", "autohide", "verbergen", "vanzelf"]),
         SettingsPlace(id: "delay", tab: .realDock, section: .hiding, title: L("Wait before it comes up"), words: ["delay", "hide", "wachten", "vertraging"], near: L("Hide the Dock by itself")),
         SettingsPlace(id: "speed", tab: .realDock, section: .hiding, title: L("Speed of sliding in and out"), words: ["speed", "fast", "slow", "snelheid", "snel", "langzaam"], near: L("Hide the Dock by itself")),
         SettingsPlace(id: "recents", tab: .realDock, section: .windows, title: L("Show recent apps"), words: ["recent", "recente"]),
         SettingsPlace(id: "bounce", tab: .realDock, section: .windows, title: L("Bounce when an app opens"), words: ["bounce", "stuiteren"]),
         SettingsPlace(id: "minimise", tab: .realDock, section: .windows, title: L("Put windows into their app's icon"), words: ["minimise", "minimize", "window", "klein maken", "venster"]),
         SettingsPlace(id: "genie", tab: .realDock, section: .windows, title: L("Effect when a window gets small"), words: ["genie", "minimise", "minimize", "effect", "geest"]),
         SettingsPlace(id: "spaces", tab: .realDock, section: .windows, title: L("Empty spaces"), words: ["spacer", "space", "gap", "lege ruimte", "ruimte", "tussenruimte"]),
         SettingsPlace(id: "search", tab: .search, section: nil, title: L("Search bar"), words: ["search", "zoeken", "zoekbalk", "spotlight"]),
         SettingsPlace(id: "shortcut", tab: .search, section: nil, title: L("Open the search bar with"), words: ["hotkey", "shortcut", "key", "space", "sneltoets", "toets", "spatie"]),
         SettingsPlace(id: "finds", tab: .search, section: nil, title: L("What it finds"), words: ["files", "folders", "recent", "sums", "bestanden", "mappen", "zoeken", "sommen"]),
         SettingsPlace(id: "files", tab: .search, section: nil, title: L("Files and folders"), words: ["files", "folders", "bestanden", "mappen"]),
         SettingsPlace(id: "spotlight", tab: .search, section: nil, title: L("And Spotlight itself?"), words: ["spotlight"]),
         SettingsPlace(id: "commandspace", tab: .search, section: nil, title: L("Use ⌘ Space for Dockiko"), words: ["command", "cmd", "⌘", "spotlight"]),
         SettingsPlace(id: "language", tab: .settings, section: nil, title: L("Language"), words: ["language", "taal", "english", "nederlands", "dutch"]),
         SettingsPlace(id: "login", tab: .settings, section: nil, title: L("Open at login"), words: ["login", "restart", "herstart", "start", "inloggen", "opstarten"]),
         SettingsPlace(id: "menubar", tab: .settings, section: nil, title: L("Icon in the menu bar"), words: ["menu bar", "menubalk"]),
         SettingsPlace(id: "calm", tab: .settings, section: nil, title: L("Calm mode"), words: ["calm", "older", "battery", "animation", "rustig", "oude mac", "batterij", "animatie"]),
         SettingsPlace(id: "style", tab: .settings, section: nil, title: L("App style"), words: ["window", "dark", "light", "theme", "venster", "donker", "licht", "thema"]),
         SettingsPlace(id: "backups", tab: .settings, section: nil, title: L("Backups"), words: ["backup", "copy", "restore", "reservekopie", "kopie", "terugzetten"]),
         SettingsPlace(id: "updates", tab: .settings, section: nil, title: L("Updates"), words: ["version", "update", "versie", "bijwerken", "nieuw"]),
         SettingsPlace(id: "daily", tab: .settings, section: nil, title: L("Check once a day"), words: ["update", "internet", "versie", "dagelijks"]),
         SettingsPlace(id: "about", tab: .settings, section: nil, title: L("About Dockiko"), words: ["problem", "coffee", "folder", "about", "probleem", "koffie", "map", "over"])]
    }

    /// The places that fit the words typed, best first: a title that starts with it, then a title with it, then other words.
    /// Two forms of one word: theme and themes, transparent and transparency, kleur and kleuren.
    static func isSameWord(_ one: String, _ other: String) -> Bool {
        let same = zip(one, other).prefix { $0 == $1 }.count
        return same >= 4 && same >= min(one.count, other.count) - 1 && max(one.count, other.count) - same <= 3
    }

    static func find(_ text: String, in places: [SettingsPlace] = all) -> [SettingsPlace] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().prefix(60)
        guard !query.isEmpty else { return [] }
        func score(_ place: SettingsPlace) -> Int? {
            let title = place.title.lowercased()
            if title.hasPrefix(query) { return 0 }
            if title.contains(query) || place.tab.title.lowercased().hasPrefix(query) { return 1 }
            // The very word someone typed counts as much as a title: "folder" is first of all a folder in My Dock.
            if place.words.contains(String(query)) { return 1 }
            if place.words.contains(where: { $0.hasPrefix(query) }) { return 2 }
            if query.count >= 3, place.words.contains(where: { $0.contains(query) }) { return 3 }
            return nil
        }
        // Nothing for the whole text: every word by itself ("hide dock", "icon size"), also in another form ("themes").
        let small: Set<String> = ["dock", "the", "my", "of", "a", "to", "de", "het", "mijn", "van", "een", "macos"]
        let words = query.split(whereSeparator: { $0 == " " || $0 == "-" }).map(String.init)
        let terms = words.filter { !small.contains($0) }
        func loose(_ place: SettingsPlace) -> Int? {
            guard !terms.isEmpty else { return nil }
            let known = place.title.lowercased().split(separator: " ").map(String.init) + place.words
            var total = 4
            for term in terms {
                if known.contains(term) { continue }
                if known.contains(where: { $0.hasPrefix(term) }) { total += 1 } else if known.contains(where: { isSameWord(term, $0) }) { total += 2 } else { return nil }
            }
            return total
        }
        var found = places.compactMap { place in score(place).map { (place, $0) } }
        if found.isEmpty { found = places.compactMap { place in loose(place).map { (place, $0) } } }
        return found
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
            Image(systemName: "magnifyingglass").foregroundColor(.quiet)
            TextField(L("Search a setting"), text: $text)
                .textFieldStyle(.plain)
                .focused($focused)
                .accessibilityLabel(L("Search the settings"))
                .onSubmit { if let first = SettingsPlace.find(text).first { go(first) } }
                .onExitCommand { text = ""; focused = false }
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.quiet) }
                    .buttonStyle(.plain).accessibilityLabel(L("Clear"))
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .frame(minWidth: 84, maxWidth: 210)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
        .background {
            // ⌘F puts the cursor in the field, as in every Mac app.
            Button("") { focused = true }.keyboardShortcut("f", modifiers: .command).opacity(0).allowsHitTesting(false)
        }
        .explained(L("Type a word, and go straight to that setting (⌘F)."))
    }

    private func go(_ place: SettingsPlace) {
        state.show(place)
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
                    Text(L("Nothing found. Try another word.")).font(.callout).foregroundColor(.quiet).padding(10)
                }
                ForEach(found) { place in
                    Button {
                        state.show(place)
                        text = ""
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: place.tab.symbol).frame(width: 18).foregroundColor(.quiet)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(place.title).font(.system(size: 13, weight: .medium))
                                Text([place.tab.title, place.section?.title].compactMap { $0 }.joined(separator: " › ")).font(.caption).foregroundColor(.quiet)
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
