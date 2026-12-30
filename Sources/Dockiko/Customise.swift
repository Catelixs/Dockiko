import AppKit
import SwiftUI
import UniformTypeIdentifiers

// More ways to make My Dock your own: ready-made looks, "More to change", and the right-click menu on My Dock itself.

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

    init(id: String, title: String, theme: DockTheme, own: MatchedLook? = nil, opacity: Double = 1, roundness: Double = 1, spacing: Double = 0.18,
         dots: DotStyle = .glow, shadow: Double = 1, effect: OpenEffect = .bounce, magnifies: Bool = true, hover: HoverEffect = .magnify,
         border: Double = 1, borderColour: UInt32? = nil) {
        (self.id, self.title, self.theme, self.own, self.opacity, self.roundness, self.spacing) = (id, title, theme, own, opacity, roundness, spacing)
        self.hover = hover == .none ? .magnify : hover
        (self.dots, self.shadow, self.effect, self.magnifies, self.border, self.borderColour) = (dots, shadow, effect, magnifies, border, borderColour)
    }

    /// The look of My Dock now, to keep under a name. A match becomes own colours, so it stays as it is.
    init(saving my: MyDockSettings, title: String) {
        self.init(id: UUID().uuidString, title: title, theme: my.theme == .match ? .own : my.theme,
                  own: my.theme == .match ? my.match.map { .own(top: $0.top, bottom: $0.bottom) } : my.theme == .own ? my.own : nil,
                  opacity: my.opacity, roundness: my.roundness, spacing: my.spacing, dots: my.dots, shadow: my.shadow,
                  effect: my.openEffect, magnifies: my.magnifies, hover: my.hover, border: my.border, borderColour: my.borderColour)
        blur = my.blur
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
    }

    static var builtIn: [DockLook] {
        [DockLook(id: "sunny", title: L("Sunny"), theme: .sun),
         DockLook(id: "glass", title: L("Clear glass"), theme: .glass, opacity: 0.85, roundness: 1.25, dots: .spark, effect: .pop, hover: .rise),
         DockLook(id: "night", title: L("Night light"), theme: .night, roundness: 0.8, dots: .glow, shadow: 1.6, effect: .glow, hover: .glow, borderColour: 0x8E7CFF),
         DockLook(id: "minimal", title: L("Minimal"), theme: .glass, opacity: 0.45, roundness: 0.5, spacing: 0.1, dots: .line, shadow: 0, effect: .none, magnifies: false, border: 0),
         DockLook(id: "candy", title: L("Candy"), theme: .own, own: .own(top: 0xFF9AD5, bottom: 0x9B6BFF), roundness: 1.3, spacing: 0.24, dots: .heart, effect: .wiggle, hover: .tilt, border: 2),
         DockLook(id: "ocean", title: L("Ocean"), theme: .own, own: .own(top: 0x3DD6FF, bottom: 0x2A5BD7), roundness: 1.1, dots: .trio, effect: .hop, hover: .wave),
         DockLook(id: "forest", title: L("Forest"), theme: .own, own: .own(top: 0x9BE15D, bottom: 0x2E8B57), roundness: 0.8, dots: .spark, hover: .rise),
         DockLook(id: "wallpaper", title: L("Like the wallpaper"), theme: .wallpaper, opacity: 0.9, roundness: 1.15, dots: .rainbow, effect: .pop)]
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

    /// Back to how My Dock looks without changes: the finer settings only, the theme stays.
    static func normalShape(_ my: inout MyDockSettings) {
        let d = MyDockSettings()
        (my.opacity, my.roundness, my.spacing, my.dots, my.shadow) = (d.opacity, d.roundness, d.spacing, d.dots, d.shadow)
        (my.blur, my.border, my.borderColour) = (d.blur, d.border, d.borderColour)
    }
}

/// The background of My Dock with all its finer settings: see-through, blur, edge and shadow.
struct MyDockBackground: View {
    let my: MyDockSettings
    let corner: Double
    /// Calm mode: no blur, which costs the most on an older Mac.
    var calm = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        let blursItself = my.theme == .glass || my.theme == .wallpaper
        ZStack {
            // Colour themes that are see-through get a blur below, so what shows through stays calm.
            if my.blur && !calm && !blursItself && my.opacity < 0.99 { DockBackground.Blur().clipShape(shape) }
            DockBackground(theme: my.theme, corner: corner, shadow: 0, blur: my.blur && !calm, border: 0, own: my.own).opacity(my.opacity)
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
            HStack(spacing: 30 * look.spacing) {
                ForEach(0..<4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.9)).frame(width: 14, height: 14)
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
struct LooksCard: View {
    @ObservedObject var settings: AppSettings
    /// In the welcome: choosing a look also turns My Dock on, and your own looks are not offered yet.
    var turnsOn = false
    var columns = 4

    var body: some View {
        let my = settings.values.myDock
        let looks = turnsOn ? DockLook.builtIn : DockLook.builtIn + settings.values.myLooks
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: columns), spacing: 12) {
            ForEach(looks) { look in
                let on = my.isOn && look.isUsed(by: my)
                Button { look.use(turnOn: turnsOn) } label: {
                    VStack(spacing: 6) {
                        // Drawn again only when the look itself changed, not at every step of a slider.
                        LookPreview(look: look).equatable()
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Color.accent : Color.primary.opacity(0.12), lineWidth: on ? 3 : 1))
                        Text(look.title).font(.caption.weight(on ? .semibold : .regular)).lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    if look.isOwn {
                        Button(L("Rename…")) { rename(look) }
                        Button(L("Remove this look")) { settings.change { $0.myLooks.removeAll { $0.id == look.id } } }
                    }
                }
                .accessibilityLabel(look.title).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        if !turnsOn {
            HStack {
                Button { save() } label: { Label(L("Save this look…"), systemImage: "plus") }
                    .disabled(settings.values.myLooks.count >= DockLook.maxOwn)
                Spacer()
                Button { LooksFile.export() } label: { Label(L("Save my looks in a file…"), systemImage: "square.and.arrow.down") }
                    .disabled(settings.values.myLooks.isEmpty)
                Button { LooksFile.importLooks() } label: { Label(L("Import looks…"), systemImage: "square.and.arrow.up") }
                    .disabled(settings.values.myLooks.count >= DockLook.maxOwn)
            }
            Text(settings.values.myLooks.count >= DockLook.maxOwn ? L("At most %@ own looks. Right-click one to remove it.", "\(DockLook.maxOwn)")
                 : L("Keeps the look of My Dock now: theme, colours, shape and effect. Right-click your own look to rename or remove it."))
                .font(.caption).foregroundColor(.secondary)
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

/// The finer settings of the look, folded away so the page stays calm. Every change shows at once in My Dock
/// and in the picture above.
struct MoreLookCard: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var state = ViewState.shared
    #if DEBUG
    /// Screenshots of a test copy: `--more` opens it.
    @Local private var open = CommandLine.arguments.contains("--more")
    #else
    @Local private var open = false
    #endif

    private var borderColour: Binding<Color> {
        Binding(get: { Color(hex: settings.values.myDock.borderColour ?? 0xFFFFFF) }, set: { colour in
            guard let rgb = NSColor(colour).usingColorSpace(.sRGB) else { return }
            let hex = UInt32((rgb.redComponent * 255).rounded()) << 16 | UInt32((rgb.greenComponent * 255).rounded()) << 8 | UInt32((rgb.blueComponent * 255).rounded())
            settings.change { $0.myDock.borderColour = hex }
        })
    }

    var body: some View {
        let my = settings.values.myDock
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 14) {
                SliderRow(title: L("See-through"), value: Binding(get: { 1 - my.opacity }, set: { new in settings.change { $0.myDock.opacity = 1 - new } }),
                          range: (1 - MyDockSettings.opacities.upperBound)...(1 - MyDockSettings.opacities.lowerBound), low: L("Not"), high: L("Very"),
                          shown: "\(Int(((1 - my.opacity) * 100).rounded()))%")
                SwitchRow(L("Blur what is behind it"), help: L("Seen where My Dock is see-through, and in the themes Glass and Wallpaper."), settings.binding(\.myDock.blur))
                SliderRow(title: L("Round corners"), value: settings.binding(\.myDock.roundness), range: MyDockSettings.roundnesses,
                          low: L("Square"), high: L("Round"))
                SliderRow(title: L("Room between the icons"), value: settings.binding(\.myDock.spacing), range: MyDockSettings.spacings,
                          low: L("Close together"), high: L("Wide"))
                SliderRow(title: L("Edge"), value: settings.binding(\.myDock.border), range: MyDockSettings.borders, low: L("None"), high: L("Thick"))
                if my.border > 0 {
                    HStack(spacing: 14) {
                        ColorPicker(L("Colour of the edge"), selection: borderColour, supportsOpacity: false)
                        if my.borderColour != nil { Button(L("Like the theme")) { settings.change { $0.myDock.borderColour = nil } } }
                    }
                }
                SliderRow(title: L("Shadow"), value: settings.binding(\.myDock.shadow), range: MyDockSettings.shadows, low: L("None"), high: L("Strong"))
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("Under open apps"))
                    MarkPicker(settings: settings)
                }
                Button(L("Back to normal")) { settings.change { DockLook.normalShape(&$0.myDock) } }
                    .help(L("Puts these settings back as they were; the theme and your apps stay."))
            }
            .padding(.top, 10)
        } label: {
            Text(L("More to change")).font(.headline)
        }
        .id("more")
        // "Search the settings" brings you here: then it opens.
        .onChange(of: state.scrollTo) { target in if target == "more" { open = true } }
        .accessibilityHint(L("See-through, blur, round corners, room between the icons, edge, shadow and marks under open apps."))
    }
}

/// The right-click menu of My Dock itself: the things you change most, without opening the window.
struct DockMenu: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        let my = settings.values.myDock
        Menu(L("Ready-made looks")) {
            ForEach(DockLook.all) { look in
                Toggle(look.title, isOn: Binding(get: { look.isUsed(by: my) }, set: { _ in look.use() }))
            }
        }
        Picker(L("Theme"), selection: settings.binding(\.myDock.theme)) {
            ForEach(DockTheme.allCases.filter { $0 != .match || my.match != nil }) { Text($0.title).tag($0) }
        }
        Button(L("Find match")) { MyDock.shared.findMatch() }
        if !settings.values.profiles.isEmpty {
            Picker(L("Profile"), selection: Binding(get: { settings.values.activeProfile }, set: { id in
                if let id { settings.change { Profiles.use(id, in: &$0) } }
            })) {
                ForEach(settings.values.profiles) { Text($0.name).tag(Optional($0.id)) }
            }
        }
        Menu(L("Size of the icons")) {
            ForEach([(L("Small"), 36.0), (L("Medium"), 48.0), (L("Big"), 64.0), (L("Very big"), 80.0)], id: \.1) { title, size in
                Toggle(title, isOn: Binding(get: { abs(my.iconSize - size) < 1 }, set: { _ in settings.change { $0.myDock.iconSize = size } }))
            }
        }
        Toggle(L("Names under the icons"), isOn: settings.binding(\.myDock.showsNames))
        Toggle(L("Hide My Dock automatically"), isOn: Binding(get: { my.autoHides }, set: { MyDock.shared.setAutoHides($0) }))
        Picker(L("Under the mouse"), selection: settings.binding(\.myDock.underMouse)) {
            ForEach(HoverEffect.allCases) { Text($0.title).tag($0) }
        }
        Toggle(L("Lock My Dock"), isOn: settings.binding(\.dockLocked))
        if !settings.values.dockLocked { Button(L("Tidy up my Dock…")) { MyDock.showTidy() } }
        Button(L("Back to the normal look")) { settings.change { DockLook.normalShape(&$0.myDock); $0.myDock.theme = MyDockSettings().theme } }
        Divider()
        Button(L("Turn off My Dock")) { settings.change { $0.myDock.isOn = false } }
        Button(L("Settings for My Dock…")) { AppDelegate.shared?.openWindow(tab: .myDock) }
    }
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
    let style: DotStyle
    let size: Double
    let edge: DockEdge
    let dark: Bool
    let accent: Color

    var body: some View {
        let along = edge == .bottom
        let plain = dark ? Color.white : Color.black.opacity(0.75)
        let small = min(max(size * 0.2, 8), 14)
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
        case .none:
            EmptyView()
        }
    }
}

/// Choose the mark under open apps by seeing it: each one under a small icon on the bar of your theme.
struct MarkPicker: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        let my = settings.values.myDock
        let dark = DockBackground.isDark(my.theme)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 10)], alignment: .leading, spacing: 10) {
            ForEach(DotStyle.allCases) { style in
                let on = my.dots == style
                Button { settings.change { $0.myDock.dots = style } } label: {
                    VStack(spacing: 5) {
                        ZStack(alignment: .bottom) {
                            MyDockBackground(my: my, corner: 10)
                            RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.92)).frame(width: 22, height: 22)
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.black.opacity(dark ? 0 : 0.2), lineWidth: 1))
                                .padding(.bottom, 14)
                            RunningMark(style: style, size: 40, edge: .bottom, dark: dark, accent: Color(hex: my.accent)).padding(.bottom, 4)
                        }
                        .frame(width: 70, height: 48)
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(on ? Color.accent : .clear, lineWidth: 2.5))
                        Text(style.title).font(.caption.weight(on ? .semibold : .regular)).lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(style.title).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
