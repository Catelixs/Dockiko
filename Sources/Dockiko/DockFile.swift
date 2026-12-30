import AppKit
import UniformTypeIdentifiers

/// My Dock in a file, to keep it or to give it to someone else: the apps, the folders and the look.
/// Only names and places of apps, nothing else of the Mac.
struct DockFile: Codable, Equatable {
    static let kindName = "Dockiko Dock"
    static let type = UTType(filenameExtension: "dockiko", conformingTo: .json) ?? .json
    /// A Dock file is small; anything bigger is no Dock file.
    static let maxBytes = 2_000_000

    var kind = Self.kindName
    var version = 1
    var entries: [DockEntry]
    var theme: DockTheme
    var edge: DockEdge
    var iconSize: Double
    var magnifies: Bool
    var hover: HoverEffect
    var openEffect: OpenEffect
    var showsRunning: Bool
    var match: MatchedLook?
    var own: MatchedLook
    var autoHides: Bool
    var opacity: Double
    var roundness: Double
    var spacing: Double
    var dots: DotStyle
    var shadow: Double
    var showsNames: Bool
    var blur: Bool
    var border: Double
    var borderColour: UInt32?
    var glass: DockGlass
    var glassTint: UInt32?
    /// Nil in a file from before 0.2.0: then it moves as it did.
    var movement: Movement?

    init(_ my: MyDockSettings) {
        (glass, glassTint, movement) = (my.glass, my.glassTint, my.movement)
        (own, autoHides) = (my.own, my.autoHides)
        (opacity, roundness, spacing, dots, shadow, showsNames) = (my.opacity, my.roundness, my.spacing, my.dots, my.shadow, my.showsNames)
        (blur, border, borderColour, hover) = (my.blur, my.border, my.borderColour, my.hover)
        (entries, theme, edge, iconSize, magnifies, openEffect, showsRunning, match) =
            (my.entries, my.theme, my.edge, my.iconSize, my.magnifies, my.openEffect, my.showsRunning, my.match)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = MyDockSettings()
        kind = c.value(.kind, "")
        version = c.value(.version, 1)
        entries = c.value(.entries, [DockEntry]())
        theme = c.value(.theme, d.theme)
        edge = c.value(.edge, d.edge)
        iconSize = c.value(.iconSize, d.iconSize)
        magnifies = c.value(.magnifies, d.magnifies)
        hover = c.value(.hover, d.hover)
        if hover == .none { hover = d.hover }
        openEffect = c.value(.openEffect, d.openEffect)
        showsRunning = c.value(.showsRunning, d.showsRunning)
        match = c.value(.match, nil as MatchedLook?)
        own = c.value(.own, d.own)
        autoHides = c.value(.autoHides, d.autoHides)
        opacity = c.value(.opacity, d.opacity)
        roundness = c.value(.roundness, d.roundness)
        spacing = c.value(.spacing, d.spacing)
        dots = c.value(.dots, d.dots)
        shadow = c.value(.shadow, d.shadow)
        showsNames = c.value(.showsNames, d.showsNames)
        blur = c.value(.blur, d.blur)
        border = c.value(.border, d.border)
        borderColour = c.value(.borderColour, nil as UInt32?)
        glass = c.value(.glass, d.glass)
        glassTint = c.value(.glassTint, nil as UInt32?)
        movement = c.value(.movement, nil as Movement?)
    }

    enum Problem: Error { case notADock, tooBig }

    static func read(_ data: Data) throws -> DockFile {
        guard data.count <= maxBytes else { throw Problem.tooBig }
        guard let file = try? JSONDecoder().decode(DockFile.self, from: data), file.kind == kindName else { throw Problem.notADock }
        return file
    }

    func data() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Puts the file in My Dock. New ids, so nothing collides; only apps (paths ending in .app), at most 200.
    /// `keepsIDs`: for a profile of your own, so a group stays the same group and keeps its icon.
    func apply(to my: inout MyDockSettings, keepsIDs: Bool = false) {
        func isApp(_ path: String) -> Bool { path.hasPrefix("/") && path.hasSuffix(".app") }
        // Each app once: twice the same app would give two tiles with one name, and removing one removed both.
        var seen = Set<String>(), hasTrash = false
        func clean(_ entry: DockEntry) -> DockEntry? {
            if entry.isTrash {
                defer { hasTrash = true }
                return hasTrash ? nil : .trash
            }
            if let place = entry.place { return Places.clean(place).map(DockEntry.place) }
            if let space = entry.space { return .spacer(space, String(entry.name.prefix(30))) }
            if let path = entry.path {
                return isApp(path) && seen.insert(path).inserted ? DockEntry(name: entry.name.isEmpty ? Apps.name(of: path) : entry.name, path: path) : nil
            }
            var inFolder = Set<String>()
            return .folder(entry.name.isEmpty ? L("Folder") : entry.name, Array(entry.apps.filter { isApp($0) && inFolder.insert($0).inserted }.prefix(200)))
        }
        var ids = Set<UUID>()
        my.entries = Array(entries.compactMap { entry -> DockEntry? in
            guard var new = clean(entry) else { return nil }
            if keepsIDs, ids.insert(entry.id).inserted { new.id = entry.id }
            return new
        }.prefix(MyDockSettings.maxEntries))
        my.theme = theme
        my.edge = edge
        my.iconSize = iconSize.isFinite ? min(max(iconSize, MyDockSettings.sizes.lowerBound), MyDockSettings.sizes.upperBound) : my.iconSize
        my.magnifies = magnifies
        if let movement { my.movement = movement }
        my.hover = hover
        my.openEffect = openEffect
        my.showsRunning = showsRunning
        my.match = match
        my.own = .own(top: own.top, bottom: own.bottom)
        my.autoHides = autoHides
        my.opacity = MyDockSettings.clamp(opacity, MyDockSettings.opacities, else: 1)
        my.roundness = MyDockSettings.clamp(roundness, MyDockSettings.roundnesses, else: 1)
        my.spacing = MyDockSettings.clamp(spacing, MyDockSettings.spacings, else: 0.18)
        my.dots = dots
        my.shadow = MyDockSettings.clamp(shadow, MyDockSettings.shadows, else: 1)
        my.blur = blur
        my.border = MyDockSettings.clamp(border, MyDockSettings.borders, else: 1)
        my.borderColour = borderColour.map { $0 & 0xFFFFFF }
        my.glass = glass
        my.glassTint = glassTint.map { $0 & 0xFFFFFF }
        my.showsNames = showsNames
        if my.theme == .match && my.match == nil { my.theme = .glass }
        my.isFilled = true
    }

    /// A Dock file from someone else: never a folder of the Mac (saving leaves them out, so only a made-up file has one,
    /// and a click in its menu would open what is inside), and apps get their own name, never one the file gives them.
    var fromOutside: DockFile {
        var file = self
        file.entries = entries.filter { $0.place == nil }.map { entry in
            var entry = entry
            if let path = entry.path { entry.name = Apps.name(of: path) }
            return entry
        }
        return file
    }

    /// Apps in the file that are not on this Mac.
    var missing: Int {
        let all = entries.compactMap(\.path) + entries.flatMap(\.apps)
        return Set(all).filter { !Apps.exists($0) }.count
    }
}

extension MyDock {
    /// Saves My Dock in a file the user chooses.
    func exportDock() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [DockFile.type]
        panel.nameFieldStringValue = L("My Dock") + ".dockiko"
        panel.prompt = L("Save")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            // Favourite folders stay out: their places say something about this Mac (such as your name).
            var file = DockFile(AppSettings.shared.values.myDock)
            file.entries.removeAll { $0.place != nil }
            try file.data().write(to: url, options: .atomic)
            ViewState.shared.message = L("My Dock is saved. Someone else can open the file with Import a Dock.")
        } catch {
            ViewState.shared.message = L("My Dock could not be saved there. Try another folder.")
        }
    }

    /// Opens a Dock file and, after asking, puts it in the place of My Dock.
    func importDock() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [DockFile.type, .json]
        panel.allowsMultipleSelection = false
        panel.prompt = L("Import")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let file: DockFile
        do {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            guard size <= DockFile.maxBytes else { throw DockFile.Problem.tooBig }
            file = try DockFile.read(try Data(contentsOf: url)).fromOutside
        } catch {
            ViewState.shared.message = L("This file is not a Dock of Dockiko.")
            return
        }
        let alert = NSAlert()
        alert.messageText = L("Put this Dock in the place of My Dock?")
        alert.informativeText = L("Your apps, folders and look of now are replaced. Save My Dock first if you want to keep it.")
        alert.addButton(withTitle: L("Import"))
        alert.addButton(withTitle: L("Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        AppSettings.shared.change { file.apply(to: &$0.myDock) }
        let missing = file.missing
        ViewState.shared.message = missing == 0 ? L("The Dock is imported.")
            : L("The Dock is imported. %@ apps are not on this Mac; they stay in the list as not found.", "\(missing)")
    }

    /// Find match is not wanted any more: the match goes, and a theme that used it becomes Glass.
    func removeMatch() {
        AppSettings.shared.change { prefs in
            if prefs.myDock.theme == .match { prefs.myDock.theme = .glass }
            prefs.myDock.match = nil
        }
    }
}
