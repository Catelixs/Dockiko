import AppKit
import SwiftUI
import UniformTypeIdentifiers

// More ways to make My Dock your own: ready-made looks, and the right-click menu on My Dock itself.

/// A complete style for My Dock with one click: theme, shape and effect. Never the apps, the size or the place.
/// The ready-made ones are built in; looks you save yourself are kept in the settings.
struct DockLook: Identifiable, Equatable, Codable {
    static let maxOwn = 12
    static let maxName = 30
    var id: String
    var title: String
    var theme: DockTheme
    /// The two colours, for a look with the theme Own.
    var own: MatchedLook?
    var opacity = 1.0
    var roundness = 1.0
    var spacing = 0.18
    var dots = DotStyle.glow
    var shadow = 1.0
    var effect = OpenEffect.bounce
    var magnifies = true
    var hover = HoverEffect.magnify
    var blur = true
    var border = 1.0
    var borderColour: UInt32?
    var glass = DockGlass.blur
    var glassTint: UInt32?

    init(id: String, title: String, theme: DockTheme, own: MatchedLook? = nil, opacity: Double = 1, roundness: Double = 1, spacing: Double = 0.18,
         dots: DotStyle = .glow, shadow: Double = 1, effect: OpenEffect = .bounce, magnifies: Bool = true, hover: HoverEffect = .magnify,
         border: Double = 1, borderColour: UInt32? = nil, glass: DockGlass = .blur) {
        (self.id, self.title, self.theme, self.own, self.opacity, self.roundness, self.spacing) = (id, title, theme, own, opacity, roundness, spacing)
        self.hover = hover == .none ? .magnify : hover
        self.glass = glass
        (self.dots, self.shadow, self.effect, self.magnifies, self.border, self.borderColour) = (dots, shadow, effect, magnifies, border, borderColour)
    }

    /// The look of My Dock now, to keep under a name. A match becomes own colours, so it stays as it is.
    init(saving my: MyDockSettings, title: String) {
        self.init(id: UUID().uuidString, title: title, theme: my.theme == .match ? .own : my.theme,
                  own: my.theme == .match ? my.match.map { .own(top: $0.top, bottom: $0.bottom) } : my.theme == .own ? my.own : nil,
                  opacity: my.opacity, roundness: my.roundness, spacing: my.spacing, dots: my.dots, shadow: my.shadow,
                  effect: my.openEffect, magnifies: my.magnifies, hover: my.hover, border: my.border, borderColour: my.borderColour)
        (blur, glass, glassTint) = (my.blur, my.glass, my.glassTint)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = MyDockSettings()
        id = c.value(.id, UUID().uuidString)
        title = String(c.value(.title, "").prefix(Self.maxName))
        theme = c.value(.theme, d.theme)
        own = c.value(.own, nil as MatchedLook?).map { .own(top: $0.top & 0xFFFFFF, bottom: $0.bottom & 0xFFFFFF) }
        if theme == .match || (theme == .own && own == nil) { theme = .glass }
        opacity = MyDockSettings.clamp(c.value(.opacity, d.opacity), MyDockSettings.opacities, else: d.opacity)
        roundness = MyDockSettings.clamp(c.value(.roundness, d.roundness), MyDockSettings.roundnesses, else: d.roundness)
        spacing = MyDockSettings.clamp(c.value(.spacing, d.spacing), MyDockSettings.spacings, else: d.spacing)
        dots = c.value(.dots, d.dots)
        shadow = MyDockSettings.clamp(c.value(.shadow, d.shadow), MyDockSettings.shadows, else: d.shadow)
        effect = c.value(.effect, d.openEffect)
        magnifies = c.value(.magnifies, d.magnifies)
        hover = c.value(.hover, d.hover)
        if hover == .none { hover = d.hover }
        blur = c.value(.blur, d.blur)
        border = MyDockSettings.clamp(c.value(.border, d.border), MyDockSettings.borders, else: d.border)
        borderColour = c.value(.borderColour, nil as UInt32?).map { $0 & 0xFFFFFF }
        glass = c.value(.glass, d.glass)
        glassTint = c.value(.glassTint, nil as UInt32?).map { $0 & 0xFFFFFF }
    }

    static var builtIn: [DockLook] {
        [mac,
         DockLook(id: "sunny", title: L("Sunny"), theme: .sun),
         DockLook(id: "glass", title: L("Clear glass"), theme: .glass, roundness: 1.25, dots: .spark, effect: .pop, hover: .rise, border: 0, glass: .clear),
         DockLook(id: "night", title: L("Night light"), theme: .night, roundness: 0.8, dots: .glow, shadow: 1.6, effect: .glow, hover: .glow, borderColour: 0x8E7CFF),
         DockLook(id: "minimal", title: L("Minimal"), theme: .glass, opacity: 0.45, roundness: 0.5, spacing: 0.1, dots: .line, shadow: 0, effect: .none, magnifies: false, border: 0),
         DockLook(id: "candy", title: L("Candy"), theme: .own, own: .own(top: 0xFF9AD5, bottom: 0x9B6BFF), roundness: 1.3, spacing: 0.24, dots: .heart, effect: .wiggle, hover: .tilt, border: 2),
         DockLook(id: "ocean", title: L("Ocean"), theme: .own, own: .own(top: 0x3DD6FF, bottom: 0x2A5BD7), roundness: 1.1, dots: .trio, effect: .hop, hover: .wave),
         DockLook(id: "forest", title: L("Forest"), theme: .own, own: .own(top: 0x9BE15D, bottom: 0x2E8B57), roundness: 0.8, dots: .spark, hover: .rise),
         DockLook(id: "wallpaper", title: L("Like the wallpaper"), theme: .wallpaper, opacity: 0.9, roundness: 1.15, dots: .rainbow, effect: .pop)]
    }

    /// As close to the Dock of macOS as possible: its glass, small dots, and bigger under the mouse only when the real Dock does that.
    static var mac: DockLook {
        DockLook(id: "mac", title: L("Like macOS"), theme: .glass, roundness: 1.3, spacing: 0.1, dots: .dot, shadow: 0.5,
                 magnifies: RealDock.shared.current.magnifies, border: 0, glass: .real)
    }

    /// How My Dock starts for someone new: like macOS, as big and at the same side as the real Dock is now.
    static func start(_ my: inout MyDockSettings, like dock: RealDockValues) {
        mac.apply(to: &my)
        my.magnifies = dock.magnifies
        my.iconSize = MyDockSettings.clamp(dock.size, MyDockSettings.sizes, else: my.iconSize)
        my.edge = dock.edge
    }

    /// The ready-made looks, then your own.
    static var all: [DockLook] { builtIn + AppSettings.shared.values.myLooks }

    var isOwn: Bool { UUID(uuidString: id) != nil }

    func apply(to my: inout MyDockSettings) {
        my.theme = theme
        if let own { my.own = own }
        (my.opacity, my.roundness, my.spacing, my.dots, my.shadow) = (opacity, roundness, spacing, dots, shadow)
        (my.openEffect, my.magnifies, my.blur, my.border, my.borderColour) = (effect, magnifies, blur, border, borderColour)
        my.hover = hover
        // What glass is made of only matters in a look of glass; the others leave your choice as it is.
        if theme == .glass { (my.glass, my.glassTint) = (glass, glassTint) }
    }

    /// My Dock with this look, for a preview.
    var settings: MyDockSettings {
        var my = AppSettings.shared.values.myDock
        apply(to: &my)
        return my
    }

    /// My Dock looks like this now.
    func isUsed(by my: MyDockSettings) -> Bool {
        var copy = my
        apply(to: &copy)
        return copy == my
    }

    /// Uses the look; with `turnOn` My Dock also comes on (from the welcome).
    func use(turnOn: Bool = false) {
        AppSettings.shared.change { apply(to: &$0.myDock) }
        if turnOn && !AppSettings.shared.values.myDock.isOn { MyDock.shared.turnOn() }
    }

    /// Keeps the look of My Dock now under a name you choose. Nil when there are already as many as fit.
    @discardableResult static func saveCurrent(_ name: String, in prefs: inout Preferences) -> String? {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxName))
        guard !name.isEmpty, prefs.myLooks.count < maxOwn else { return nil }
        let look = DockLook(saving: prefs.myDock, title: name)
        prefs.myLooks.append(look)
        return look.id
    }
}

/// The background of My Dock with all its finer settings: see-through, blur, edge and shadow.
struct MyDockBackground: View {
    let my: MyDockSettings
    let corner: Double
    /// Calm mode: no blur, which costs the most on an older Mac.
    var calm = false

    /// How solid the bar is drawn, and whether what is behind it is blurred. The glass of macOS is see-through by itself:
    /// fading or not blurring it as well would leave nothing of its effect, so those two choices are not for it.
    static func drawn(_ my: MyDockSettings, calm: Bool) -> (opacity: Double, blur: Bool) {
        my.hasRealGlass && !calm ? (1, true) : (my.opacity, my.blur && !calm)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        let drawn = Self.drawn(my, calm: calm)
        let blursItself = my.theme == .glass || my.theme == .wallpaper
        ZStack {
            // Colour themes that are see-through get a blur below, so what shows through stays calm.
            if my.blur && !calm && !blursItself && my.opacity < 0.99 { DockBackground.Blur().clipShape(shape) }
            DockBackground(theme: my.theme, corner: corner, shadow: 0, blur: drawn.blur, border: 0, own: my.own, glass: my.glass, glassTint: my.glassTint).opacity(drawn.opacity)
        }
        .overlay(shape.strokeBorder(my.borderColour.map { Color(hex: $0) } ?? .white.opacity(my.theme == .night ? 0.16 : 0.38), lineWidth: my.border))
        .shadow(color: .black.opacity(min(0.25 * my.shadow, 0.6)), radius: 12 * max(my.shadow, 0.5), y: 4 * my.shadow)
    }
}

/// A small picture of a look: its bar with four white blocks.
struct LookPreview: View, Equatable {
    let look: DockLook
    var height = 64.0

    var body: some View {
        let my = look.settings
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x8A8FA8).opacity(0.35))
            HStack(spacing: 24 * look.spacing) {
                ForEach(0..<4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.9)).frame(width: 11, height: 11)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.black.opacity(look.theme == .night ? 0 : 0.22), lineWidth: 1))
                }
            }
            .padding(.horizontal, 9).padding(.vertical, 7)
            .background(MyDockBackground(my: my, corner: min(10 * look.roundness, 14)))
        }
        .frame(height: height)
    }
}

/// Ready-made looks, and your own: one click, and My Dock has a whole new style.
struct LooksGrid: View {
    @ObservedObject var settings: AppSettings
    /// In the welcome: choosing a look also turns My Dock on, and your own looks are not offered yet.
    var turnsOn = false

    var body: some View {
        let my = settings.values.myDock
        let looks = turnsOn ? DockLook.builtIn : DockLook.builtIn + settings.values.myLooks
        let isFull = settings.values.myLooks.count >= DockLook.maxOwn
        // Narrow enough for the nine of Dockiko next to each other, also in the smallest window.
        TileGrid(width: turnsOn ? 140 : 84) {
            ForEach(looks) { look in
                ChoiceTile(id: "look \(look.id)", title: look.title, isOn: (my.isOn || !turnsOn) && look.isUsed(by: my), height: turnsOn ? 64 : 50, change: { look.apply(to: &$0) },
                           pick: { look.use(turnOn: turnsOn) }) { _ in
                    // Drawn again only when the look itself changed, not at every step of a slider.
                    LookPreview(look: look, height: turnsOn ? 64 : 50).equatable()
                }
                .contextMenu {
                    if look.isOwn {
                        Button(L("Rename…")) { rename(look) }
                        Button(L("Remove this look")) { settings.change { $0.myLooks.removeAll { $0.id == look.id } } }
                    }
                }
            }
        }
        if !turnsOn {
            HStack {
                Button { save() } label: { Label(L("Save this look…"), systemImage: "plus") }.disabled(isFull)
                    .explained(isFull ? L("At most %@ own looks. Right-click one to remove it.", "\(DockLook.maxOwn)")
                               : L("Keeps the look of My Dock now under a name. Right-click your own look to rename or remove it."))
                Spacer()
                Menu {
                    Button(L("Save my looks in a file…")) { LooksFile.export() }.disabled(settings.values.myLooks.isEmpty)
                    Button(L("Import looks…")) { LooksFile.importLooks() }.disabled(isFull)
                } label: { Label(L("More"), systemImage: "ellipsis.circle").labelStyle(.titleAndIcon) }
                    .pillMenu().explained(L("Keep or share your looks as a file."))
            }
        }
    }

    private func save() {
        guard let name = Profiles.askName(title: L("Save this look"), button: L("Save"), text: L("For example Calm, Party or Work.")) else { return }
        settings.change { DockLook.saveCurrent(name, in: &$0) }
    }

    private func rename(_ look: DockLook) {
        guard let name = Profiles.askName(title: L("Rename this look"), button: L("Rename"), name: look.title, text: "") else { return }
        settings.change { prefs in
            if let i = prefs.myLooks.firstIndex(where: { $0.id == look.id }) { prefs.myLooks[i].title = String(name.prefix(DockLook.maxName)) }
        }
    }
}

/// The right-click menu of My Dock itself: the things you change most, without opening the window.
struct DockMenu: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        let my = settings.values.myDock, dock = MyDock.shared
        Menu(L("Ready-made looks")) {
            ForEach(DockLook.all) { look in
                Toggle(look.title, isOn: Binding(get: { look.isUsed(by: my) }, set: { _ in look.use() }))
            }
            Divider()
            Button(L("Find match")) { dock.findMatch() }
            Button(L("Back to the normal look")) { settings.change { DockLook.mac.apply(to: &$0.myDock) } }
        }
        Picker(L("Theme"), selection: settings.binding(\.myDock.theme)) {
            ForEach(DockTheme.allCases.filter { $0 != .match || my.match != nil }) { Text($0.title).tag($0) }
        }
        Menu(L("Size of the icons")) {
            ForEach([(L("Small"), 36.0), (L("Medium"), 48.0), (L("Big"), 64.0), (L("Very big"), 80.0)], id: \.1) { title, size in
                Toggle(title, isOn: Binding(get: { abs(my.iconSize - size) < 1 }, set: { _ in settings.change { $0.myDock.iconSize = size } }))
            }
        }
        Picker(L("Under the mouse"), selection: settings.binding(\.myDock.underMouse)) {
            ForEach(HoverEffect.allCases) { Text($0.title).tag($0) }
        }
        if !settings.values.profiles.isEmpty {
            Picker(L("Profile"), selection: Binding(get: { settings.values.activeProfile }, set: { id in
                if let id { settings.change { Profiles.use(id, in: &$0) } }
            })) {
                ForEach(settings.values.profiles) { Text($0.name).tag(Optional($0.id)) }
            }
        }
        Divider()
        Toggle(L("Names under the icons"), isOn: settings.binding(\.myDock.showsNames))
        Toggle(L("Hide My Dock automatically"), isOn: Binding(get: { my.autoHides }, set: { dock.setAutoHides($0) }))
        Toggle(L("Lock My Dock"), isOn: settings.binding(\.dockLocked))
        Divider()
        if !settings.values.dockLocked {
            if let removed = dock.lastRemoved { Button(L("Put back “%@”", removed.entry.title)) { dock.undoRemove() } }
            Button(L("Tidy up my Dock…")) { MyDock.showTidy() }
        }
        Button(L("Turn off My Dock")) { settings.change { $0.myDock.isOn = false } }
        Divider()
        DockSettingsButton()
    }
}

/// The way to the window, in the menu of the bar and of every icon.
struct DockSettingsButton: View {
    var body: some View { Button(L("Settings for My Dock…")) { AppDelegate.shared?.openWindow(tab: .myDock) } }
}

/// Your own looks in a file, to keep or to share. Only looks: no apps, nothing else of the Mac.
struct LooksFile: Codable {
    static let kindName = "Dockiko Looks"
    static let type = UTType(filenameExtension: "dockikolooks", conformingTo: .json) ?? .json
    static let maxBytes = 1_000_000
    var kind = Self.kindName
    var looks: [DockLook]

    init(looks: [DockLook]) { self.looks = looks }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = c.value(.kind, "")
        looks = c.value(.looks, [Lossy<DockLook>]()).compactMap(\.value)
    }

    static func read(_ data: Data) -> [DockLook]? {
        guard data.count <= maxBytes, let file = try? JSONDecoder().decode(LooksFile.self, from: data), file.kind == kindName else { return nil }
        return file.looks
    }

    /// Adds looks from a file with new ids and a name, as many as still fit. Gives how many came in.
    @discardableResult static func merge(_ looks: [DockLook], into prefs: inout Preferences) -> Int {
        var added = 0
        for var look in looks where prefs.myLooks.count < DockLook.maxOwn {
            look.id = UUID().uuidString
            look.title = String(look.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(DockLook.maxName))
            if look.title.isEmpty { look.title = L("Look") }
            prefs.myLooks.append(look)
            added += 1
        }
        return added
    }

    static func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = L("My looks") + ".dockikolooks"
        panel.prompt = L("Save")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(LooksFile(looks: AppSettings.shared.values.myLooks)).write(to: url, options: .atomic)
            ViewState.shared.message = L("Your looks are saved. Someone else can add them with Import looks.")
        } catch {
            ViewState.shared.message = L("Your looks could not be saved there. Try another folder.")
        }
    }

    static func importLooks() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [type, .json]
        panel.allowsMultipleSelection = false
        panel.prompt = L("Import")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= maxBytes, let data = try? Data(contentsOf: url), let looks = read(data), !looks.isEmpty else {
            ViewState.shared.message = L("This file holds no looks of Dockiko.")
            return
        }
        var added = 0
        AppSettings.shared.change { added = merge(looks, into: &$0) }
        ViewState.shared.message = added == looks.count ? L("%@ looks were added.", "\(added)")
            : L("%@ of %@ looks were added: there is room for %@ own looks.", "\(added)", "\(looks.count)", "\(DockLook.maxOwn)")
    }
}

/// The mark under an open app: a soft light in the colour of the theme, a sparkle, a heart, a small rainbow,
/// three dots, the classic dot or line, or nothing. Drawn once, never animated: it costs nothing while it shows.
struct RunningMark: View {
    @ObservedObject private var ownMark = OwnMark.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let style: DotStyle
    let size: Double
    let edge: DockEdge
    let dark: Bool
    let accent: Color

    var body: some View {
        let along = edge == .bottom
        let plain = dark ? Color.white : Color.black.opacity(0.75)
        let small = DotStyle.spark.height(size: size)
        // On a light bar a soft dark edge keeps a coloured mark visible; on a dark bar a light one.
        let edgeShade = dark ? Color.white.opacity(0.35) : Color.black.opacity(0.35)
        switch style {
        case .glow:
            // A small light: one crisp shape with a soft shine in the colour of the theme around it.
            Capsule().fill(Color.white)
                .frame(width: along ? max(size * 0.16, 8) : 4, height: along ? 4 : max(size * 0.16, 8))
                .shadow(color: accent, radius: 2).shadow(color: accent.opacity(0.8), radius: 4)
        case .spark:
            // A symbol brings its own baseline; in a box of its own it is centred like the other marks.
            Color.clear.frame(width: small, height: small).overlay(Image(systemName: "sparkle").font(.system(size: small, weight: .bold)).foregroundColor(.white)
                .shadow(color: accent, radius: 2.5).shadow(color: edgeShade, radius: 0.8))
        case .heart:
            Color.clear.frame(width: small, height: small).overlay(Image(systemName: "heart.fill").font(.system(size: small * 0.85, weight: .bold)).foregroundColor(Color(hex: 0xFF3B6B))
                .shadow(color: .white.opacity(0.9), radius: 1).shadow(color: edgeShade, radius: 0.8))
        case .rainbow:
            Capsule().fill(LinearGradient(colors: [Color(hex: 0xFF5F6D), Color(hex: 0xFFB33D), Color(hex: 0xFFE14D), Color(hex: 0x5EE08A),
                                                   Color(hex: 0x4DB8FF), Color(hex: 0xA77BFF)],
                                          startPoint: along ? .leading : .top, endPoint: along ? .trailing : .bottom))
                .frame(width: along ? size * 0.4 : 3.5, height: along ? 3.5 : size * 0.4)
        case .trio:
            let dot = Circle().fill(accent).frame(width: 4, height: 4).shadow(color: edgeShade, radius: 0.8)
            if along { HStack(spacing: 2.5) { dot; dot; dot } } else { VStack(spacing: 2.5) { dot; dot; dot } }
        case .dot:
            Circle().fill(plain).frame(width: 4.5, height: 4.5)
        case .line:
            Capsule().fill(plain).frame(width: along ? size * 0.3 : 3, height: along ? 3 : size * 0.3)
        case .own:
            let side = style.height(size: size)
            if let frames = ownMark.frames {
                OwnMarkView(frames: frames, moves: !reduceMotion && !AppSettings.shared.values.calm).frame(width: side, height: side)
            } else {
                // The picture is gone, or this look came from someone else.
                Circle().fill(plain).frame(width: 4.5, height: 4.5)
            }
        case .none:
            EmptyView()
        }
    }
}
