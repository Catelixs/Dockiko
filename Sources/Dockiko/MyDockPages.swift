import AppKit
import SwiftUI

// The parts of the page My Dock, sorted by what you see: Style, Bar, Icons, Movement and Place (Apps is in MainView.swift).

/// My Dock › Style: a whole look with one click.
struct StylePage: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        FirstHints(settings: settings)
        Card(title: L("Ready-made looks")) { LooksGrid(settings: settings) }
        Text(L("Tip: right-click the bar of My Dock, between the icons, to change the look, the profile or the size without this window."))
            .font(.caption)
        CoffeeNote(dutch: settings.isDutch).frame(maxWidth: .infinity)
    }
}

/// My Dock › Bar: what is behind the icons.
struct BarPage: View {
    @ObservedObject var settings: AppSettings

    private static func hex(_ colour: Color) -> UInt32? {
        guard let rgb = NSColor(colour).usingColorSpace(.sRGB) else { return nil }
        return UInt32((rgb.redComponent * 255).rounded()) << 16 | UInt32((rgb.greenComponent * 255).rounded()) << 8 | UInt32((rgb.blueComponent * 255).rounded())
    }

    /// One of the two own colours, as a colour well can change it.
    private func ownColour(_ key: WritableKeyPath<MatchedLook, UInt32>) -> Binding<Color> {
        Binding(get: { Color(hex: settings.values.myDock.own[keyPath: key]) }, set: { colour in
            guard let hex = Self.hex(colour) else { return }
            settings.change(key) { prefs in
                var look = prefs.myDock.own
                look[keyPath: key] = hex
                prefs.myDock.own = .own(top: look.top, bottom: look.bottom)
            }
        })
    }

    private func colour(_ key: WritableKeyPath<Preferences, UInt32?>) -> Binding<Color> {
        Binding(get: { Color(hex: settings.values[keyPath: key] ?? 0xFFFFFF) }, set: { colour in
            if let hex = Self.hex(colour) { settings.change(key) { $0[keyPath: key] = hex } }
        })
    }

    var body: some View {
        let my = settings.values.myDock
        Card(title: L("Theme"), subtitle: L("Only the colours, also of the search bar; shape and movement stay. Find match makes them from your wallpaper.")) {
            TileGrid {
                ForEach(DockTheme.allCases.filter { $0 != .match || my.match != nil }) { theme in
                    ChoiceTile(id: "theme \(theme.rawValue)", title: theme.title, isOn: my.theme == theme, change: { $0.theme = theme },
                               pick: { settings.change { $0.myDock.theme = theme } }) { _ in
                        LookPreview(look: Self.look(theme, my), height: 58).equatable()
                    }
                }
                ChoiceTile(id: "find match", title: L("Find match"), isOn: false,
                           says: L("Makes a theme from the colours of your wallpaper. Every click is another idea."),
                           pick: { MyDock.shared.findMatch() }) { _ in
                    Image(systemName: "sparkle.magnifyingglass").font(.system(size: 22)).foregroundColor(.accent).frame(maxHeight: .infinity)
                }
            }
            if my.theme == .match {
                SwitchRow(L("Change along with the wallpaper"), help: L("With another wallpaper, the colours of My Dock change too."), settings.binding(\.myDock.followsWallpaper))
                HStack {
                    Spacer()
                    Button(L("Remove match")) { MyDock.shared.removeMatch() }.controlSize(.small).explained(L("Goes back to a theme without the colours of your wallpaper."))
                }
            }
            if my.theme == .own {
                ControlRow(title: L("Your own colours"), help: L("The bar runs from the top colour to the bottom colour.")) {
                    if let match = my.match {
                        Button(L("Start from the match")) { settings.change { $0.myDock.own = .own(top: match.top, bottom: match.bottom) } }
                            .explained(L("Takes the colours of Find match, so you can change them a little."))
                    }
                    ColorPicker(L("Top"), selection: ownColour(\.top), supportsOpacity: false)
                    ColorPicker(L("Bottom"), selection: ownColour(\.bottom), supportsOpacity: false)
                }
            }
        }
        if my.theme == .glass && DockGlass.isPossible {
            if settings.values.calm && my.hasRealGlass {
                Hint(text: L("Calm mode is on, so the glass shows without its effect."), button: L("Turn calm mode off")) { settings.change { $0.calm = false } }
            }
            Card(title: L("Kind of glass")) {
                TileGrid(width: 130) {
                    ForEach(DockGlass.allCases) { glass in
                        ChoiceTile(id: "glass \(glass.rawValue)", title: glass.title, isOn: my.glass == glass, change: { $0.glass = glass },
                                   pick: { settings.change { $0.myDock.glass = glass } }) { _ in GlassPicture(glass: glass).equatable() }
                    }
                }
                if my.glass != .blur {
                    ControlRow(title: L("Colour in the glass"), help: L("Gives the glass a breath of a colour.")) {
                        // Without a colour the well would show white, as if that was chosen.
                        if my.glassTint != nil {
                            Button(L("No colour")) { settings.change { $0.myDock.glassTint = nil } }.explained(L("Clear glass again."))
                            ColorPicker(L("Colour in the glass"), selection: colour(\.myDock.glassTint), supportsOpacity: false).labelsHidden()
                        } else {
                            Text(L("None")).foregroundColor(.quiet)
                            Button(L("Add a colour")) { settings.change { $0.myDock.glassTint = 0xFF9A3D } }
                        }
                    }
                }
            }
        }
        Card {
            SliderRow(title: L("Round corners"), symbol: "app", help: L("How round the corners of the bar are."), value: settings.binding(\.myDock.roundness), range: MyDockSettings.roundnesses, unit: "%", factor: 100, normal: DockLook.mac.roundness)
            // The glass of macOS is see-through by itself.
            if !my.hasRealGlass {
                SliderRow(title: L("See-through"), symbol: "circle.lefthalf.filled", help: L("How much of your wallpaper you see through the bar."),
                          value: Binding(get: { 1 - my.opacity }, set: { new in settings.change(\Preferences.myDock.opacity) { $0.myDock.opacity = 1 - new } }),
                          range: (1 - MyDockSettings.opacities.upperBound)...(1 - MyDockSettings.opacities.lowerBound), unit: "%", factor: 100, normal: 1 - DockLook.mac.opacity)
            }
        }
        MoreCards(id: .bar, text: my.hasRealGlass ? L("Shadow and edge") : L("Shadow, edge and blur")) {
            Card {
                SliderRow(title: L("Shadow"), symbol: "square.on.square", help: L("How dark the shadow around the bar is. 0 is no shadow."), value: settings.binding(\.myDock.shadow), range: MyDockSettings.shadows, unit: "%", factor: 100, normal: DockLook.mac.shadow)
                SliderRow(title: L("Edge"), symbol: "square.dashed", help: L("How thick the line around the bar is. 0 is no line."), value: settings.binding(\.myDock.border), range: MyDockSettings.borders, unit: "pt", decimals: 1, normal: DockLook.mac.border)
                if my.border > 0 {
                    ControlRow(title: L("Colour of the edge"), symbol: "paintpalette", help: L("The colour of the line around the bar.")) {
                        if my.borderColour != nil { Button(L("Like the theme")) { settings.change { $0.myDock.borderColour = nil } }.explained(L("The line gets the colour of the theme again.")) }
                        ColorPicker(L("Colour of the edge"), selection: colour(\.myDock.borderColour), supportsOpacity: false).labelsHidden()
                    }
                }
                if !my.hasRealGlass {
                    SwitchRow(L("Blur what is behind it"), symbol: "aqi.medium", help: L("Makes what is behind a see-through bar soft, so the icons stay clear."), settings.binding(\.myDock.blur))
                }
            }
        }
        ResetButton {
            settings.change { prefs in
                let d = DockLook.mac
                (prefs.myDock.theme, prefs.myDock.glass, prefs.myDock.glassTint, prefs.myDock.own) = (d.theme, d.glass, d.glassTint, MyDockSettings().own)
                (prefs.myDock.roundness, prefs.myDock.opacity, prefs.myDock.shadow, prefs.myDock.blur) = (d.roundness, d.opacity, d.shadow, d.blur)
                (prefs.myDock.border, prefs.myDock.borderColour, prefs.myDock.followsWallpaper) = (d.border, d.borderColour, true)
            }
        }
    }

    /// A theme by itself, without your other choices: what you compare is the theme.
    private static func look(_ theme: DockTheme, _ my: MyDockSettings) -> DockLook {
        switch theme {
        case .match: return DockLook(id: "match", title: "", theme: .own, own: my.match)
        case .own: return DockLook(id: "own", title: "", theme: .own, own: my.own)
        default: return DockLook(id: theme.rawValue, title: "", theme: theme)
        }
    }
}

/// My Dock › Icons: how big, how far apart, and what is under them.
struct IconsPage: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var own = OwnMark.shared

    var body: some View {
        let my = settings.values.myDock, path = PictureApps.paths(my).first ?? ""
        Card {
            SliderRow(title: L("Size of the icons"), symbol: "arrow.up.left.and.arrow.down.right", help: L("How big the icons in My Dock are."), value: settings.binding(\.myDock.iconSize), range: MyDockSettings.sizes, unit: "pt", normal: MyDockSettings().iconSize)
            SliderRow(title: L("Room between the icons"), symbol: "arrow.left.and.right", help: L("How far apart the icons are."), value: settings.binding(\.myDock.spacing), range: MyDockSettings.spacings, unit: "%", factor: 100, normal: DockLook.mac.spacing)
            SwitchRow(L("Names under the icons"), symbol: "textformat", help: L("Shows the name of each app under its icon, not only under the mouse."), settings.binding(\.myDock.showsNames))
            SwitchRow(L("How full the Trash is"), symbol: "trash", help: L("The Trash fills up with rubbish, and its name tells how many things are in it."), settings.binding(\.myDock.showsTrashLevel))
        }
        Card(title: L("Under open apps")) {
            TileGrid(width: 84) {
                ForEach(DotStyle.allCases.filter { $0 != .own || own.exists }) { style in
                    ChoiceTile(id: "mark \(style.rawValue)", title: style.title, isOn: my.dots == style, change: { $0.dots = style },
                               pick: { settings.change { $0.myDock.dots = style } }) { _ in
                        MarkPicture(style: style, path: path, accent: Color(hex: my.accent))
                    }
                }
                ChoiceTile(id: "own mark", title: own.exists ? L("Another picture…") : L("Your own…"), isOn: false,
                           says: L("A picture or a GIF of your own. Dockiko makes it small, so it fits."), pick: { OwnMark.choose() }) { _ in
                    Image(systemName: "plus").font(.system(size: 20, weight: .medium)).foregroundColor(.accent).frame(maxHeight: .infinity)
                }
            }
        }
        ResetButton {
            settings.change { prefs in
                let d = MyDockSettings()
                (prefs.myDock.iconSize, prefs.myDock.showsNames) = (d.iconSize, d.showsNames)
                prefs.myDock.showsTrashLevel = d.showsTrashLevel
                (prefs.myDock.spacing, prefs.myDock.dots) = (DockLook.mac.spacing, DockLook.mac.dots)
            }
        }
    }
}

/// My Dock › Movement: under the mouse, when an app opens, and how it all moves.
struct MovementPage: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        let my = settings.values.myDock, paths = PictureApps.paths(my), path = paths.first ?? ""
        if settings.values.calm {
            Hint(text: L("Calm mode is on, so nothing moves."), button: L("Turn calm mode off")) { settings.change { $0.calm = false } }
        }
        Card(title: L("Under the mouse")) {
            TileGrid {
                ForEach(HoverEffect.allCases) { effect in
                    ChoiceTile(id: "mouse \(effect.rawValue)", title: effect.title, isOn: my.underMouse == effect, show: .mouse, change: { $0.underMouse = effect },
                               pick: { settings.change { $0.myDock.underMouse = effect } }) { plays in
                        HoverPicture(effect: effect, paths: paths, plays: plays)
                    }
                }
            }
        }
        Card(title: L("When an app opens")) {
            TileGrid {
                ForEach(OpenEffect.allCases) { effect in
                    ChoiceTile(id: "open \(effect.rawValue)", title: effect.title, isOn: my.openEffect == effect, show: .open, change: { $0.openEffect = effect },
                               pick: { settings.change { $0.myDock.openEffect = effect } }) { plays in
                        OpenPicture(effect: effect, path: path, plays: plays)
                    }
                }
            }
        }
        MoreCards(id: .movement, text: L("How it moves")) {
            Card(title: L("How it moves"), subtitle: L("The icons under the mouse, and My Dock when it slides away and comes back.")) {
                TileGrid {
                    ForEach(MoveCurve.allCases) { curve in
                        let movement = with(my.movement) { $0.curve = curve }
                        ChoiceTile(id: "curve \(curve.rawValue)", title: curve.title, isOn: my.movement.curve == curve, show: .mouse, change: { $0.movement.curve = curve },
                                   pick: { settings.change { $0.myDock.movement.curve = curve } }) { plays in
                            MovementTilePicture(movement: movement, path: path, plays: plays)
                        }
                    }
                }
                if my.movement.hasTime {
                    Divider()
                    Text(L("Where it shows"))
                    TileGrid {
                        ForEach(MoveSide.allCases) { side in
                            let movement = with(my.movement) { $0.side = side }
                            ChoiceTile(id: "curve side \(side.rawValue)", title: side.title, isOn: my.movement.side == side, show: .mouse, change: { $0.movement.side = side },
                                       pick: { settings.change { $0.myDock.movement.side = side } }) { plays in
                                MovementTilePicture(movement: movement, path: path, plays: plays)
                            }
                        }
                    }
                    SliderRow(title: L("How long"), symbol: "timer", help: L("How long one movement takes. Shorter feels faster."), value: settings.binding(\.myDock.movement.duration), range: Movement.durations, unit: "s", decimals: 2, normal: Movement().duration)
                    if my.movement.curve == .ease {
                        SliderRow(title: L("How strong"), symbol: "dial.medium", help: L("How clearly it starts or ends slowly."), value: settings.binding(\.myDock.movement.strength), range: Movement.strengths, decimals: 1, normal: Movement().strength)
                    }
                }
            }
        }
        ResetButton {
            settings.change { prefs in
                let d = MyDockSettings()
                (prefs.myDock.magnifies, prefs.myDock.hover, prefs.myDock.movement, prefs.myDock.openEffect) = (d.magnifies, d.hover, d.movement, d.openEffect)
            }
        }
    }

    private func with(_ movement: Movement, _ body: (inout Movement) -> Void) -> Movement {
        var copy = movement
        body(&copy)
        return copy
    }
}

/// The side of the screen, as three small screens.
struct EdgeTiles: View {
    @Binding var edge: DockEdge
    var id = "edge"

    var body: some View {
        TileGrid {
            ForEach(DockEdge.allCases) { side in
                ChoiceTile(id: "\(id) \(side.rawValue)", title: side.title, isOn: edge == side,
                           says: L("The Dock at this side of the screen. Click to choose it."), pick: { edge = side }) { _ in EdgePicture(edge: side) }
            }
        }
    }
}

/// My Dock › Place: where it is, when it hides, and how you call it.
struct PlacePage: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        let my = settings.values.myDock
        Card(title: L("Place on the screen")) {
            EdgeTiles(edge: settings.binding(\.myDock.edge))
            if NSScreen.screens.count > 1 || my.everyScreen {
                SwitchRow(L("On every screen"), help: L("Each screen gets its own My Dock, with the same apps and look."), settings.binding(\.myDock.everyScreen))
                if !my.everyScreen {
                    PickerRow(title: L("Screen"), help: L("The screen My Dock is on."), selection: settings.binding(\.myDock.screen)) {
                        Text(L("Main screen")).tag(String?.none)
                        ForEach(NSScreen.screens.filter { !$0.key.isEmpty }, id: \.key) { screen in Text(screen.localizedName).tag(Optional(screen.key)) }
                    }
                }
            }
        }
        Card {
            SwitchRow(L("Hide My Dock automatically"), help: L("My Dock slides away over the edge, and comes back when you move the mouse to that edge."),
                      Binding(get: { my.autoHides }, set: { MyDock.shared.setAutoHides($0) }))
            SwitchRow(L("Hide the Dock of macOS"), help: L("Hides the Dock of macOS so My Dock takes its place; ⌥⌘D shows it again. Turn this off and it comes back as it was."), settings.binding(\.myDock.hidesRealDock))
            SameEdgeHint(settings: settings)
            SwitchRow(L("Lock My Dock"), help: L("Nothing can be moved, added or removed by accident on My Dock itself. Here you still can."),
                      settings.binding(\.dockLocked))
            PickerRow(title: L("Shortcut to show or hide My Dock"), help: L("These keys show or hide My Dock, in every app."), selection: settings.binding(\.myDockKey)) {
                ForEach(MyDockKey.allCases) { Text($0.title).tag($0) }
            }
            if settings.values.myDockKey != .off && HotKey.myDock.isTaken {
                Label(L("Another app already uses this shortcut. Choose another one."), systemImage: "exclamationmark.triangle.fill").foregroundColor(.notice).font(.callout)
            }
        }
        ResetButton {
            settings.change { prefs in
                let d = MyDockSettings()
                (prefs.myDock.edge, prefs.myDock.autoHides) = (d.edge, d.autoHides)
                (prefs.myDock.everyScreen, prefs.myDock.screen) = (d.everyScreen, d.screen)
                (prefs.myDockKey, prefs.dockLocked) = (.off, false)
            }
        }
    }
}
