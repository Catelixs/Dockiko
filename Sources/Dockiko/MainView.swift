import AppKit
import SwiftUI
import UniformTypeIdentifiers

// The window: a bar with pages at the top (like Curviko), and big friendly cards.

struct MainView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var state: ViewState
    @Environment(\.colorScheme) private var scheme
    @Local private var searchText = ""

    var body: some View {
        let style = UIStyle(settings.values, dark: scheme == .dark)
        VStack(spacing: 0) {
            topBar
            Divider().opacity(0.5)
            ScrollViewReader { reader in ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let message = state.message { Banner(text: message) { state.message = nil } }
                    switch state.tab {
                    case .home: HomePage(settings: settings, state: state)
                    case .realDock: RealDockPage(dock: RealDock.shared)
                    case .myDock: MyDockPage(settings: settings)
                    case .search: SearchPage(settings: settings)
                    case .settings: SettingsPage(settings: settings)
                    }
                }
                .padding(24)
                .frame(maxWidth: 980)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: state.scrollTo) { target in if let target { reader.scrollTo(target, anchor: .top) } }
            }
            if state.tab == .realDock { ApplyBar(dock: RealDock.shared) }
            if state.tab == .home && !settings.values.knowsBasics { WelcomeBar(settings: settings) }
        }
        .overlay(alignment: .topTrailing) { SettingsSearchResults(state: state, text: $searchText) }
        // "Tidy up my Dock": from the My Dock page, the right-click menu of My Dock and the search bar.
        .sheet(isPresented: $state.showsTidy) { TidySheet(settings: settings, isShown: $state.showsTidy) }
        .background(ThemeBackground(style: style).ignoresSafeArea())
        .tint(Color.accent)
        .frame(minWidth: 760, minHeight: 560)
        // Each page knows the words of the language chosen now.
        .id(settings.values.language)
    }

    private var topBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                Text("Dockiko").font(.system(size: 15, weight: .semibold))
                Text(L("Beta")).font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(Color(hex: 0xFFB347).opacity(0.35)))
            }
            HStack(spacing: 2) {
                ForEach(AppTab.allCases) { tab in
                    let on = state.tab == tab
                    Button { state.tab = tab } label: {
                        Label(tab.title, systemImage: tab.symbol).labelStyle(.titleAndIcon)
                            .font(.system(size: 13, weight: on ? .semibold : .regular))
                            .lineLimit(1).fixedSize()
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Capsule().fill(Color.primary.opacity(on ? 0.12 : 0)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(3)
            .background(Capsule().fill(Color.primary.opacity(0.05)))
            Spacer()
            SettingsSearchField(state: state, text: $searchText)
        }
        .padding(.leading, 84).padding(.trailing, 20).frame(height: 52)
    }
}

// MARK: - Building blocks

/// An invisible spot that "Search the settings" can scroll to.
struct Anchor: View {
    let id: String
    var body: some View { Color.clear.frame(height: 0).id(id) }
}

/// Puts one part of the settings back as it was at the first start, after asking.
struct ResetButton: View {
    let action: () -> Void

    var body: some View {
        HStack {
            Spacer()
            Button(L("Put this part back")) {
                let alert = NSAlert()
                alert.messageText = L("Put this part back as it was at the start?")
                alert.informativeText = L("Only the settings in this part change. Your apps, profiles and looks stay.")
                alert.addButton(withTitle: L("Put back"))
                alert.addButton(withTitle: L("Cancel"))
                if alert.runModal() == .alertFirstButtonReturn { action() }
            }
            .controlSize(.small)
        }
    }
}

struct Card<Content: View>: View {
    var title: String?
    var subtitle: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    if let subtitle { Text(subtitle).font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.background.opacity(0.72)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
    }
}

/// The big coloured card at the top of a page.
struct Hero<Content: View>: View {
    let title: String
    let text: String
    var colours: [Color] = [Color(hex: 0xFFE2A8), Color(hex: 0xFFC8A0), Color(hex: 0xFFB0A0)]
    @ViewBuilder var content: Content

    var body: some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.system(size: 28, weight: .bold)).foregroundColor(.black.opacity(0.85))
                Text(text).font(.system(size: 14)).foregroundColor(.black.opacity(0.62)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            content
        }
        .padding(26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(LinearGradient(colors: colours, startPoint: .topLeading, endPoint: .bottomTrailing)))
        .environment(\.colorScheme, .light)
    }
}

struct Banner: View {
    let text: String
    let close: () -> Void
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "info.circle.fill").foregroundColor(.orange)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: close) { Image(systemName: "xmark").font(.caption.weight(.bold)) }.buttonStyle(.plain).accessibilityLabel(L("Close"))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.13)))
    }
}

/// A short note with one way out.
struct Hint: View {
    let text: String
    let button: String
    let action: () -> Void
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "info.circle.fill").foregroundColor(.orange)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(button, action: action)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.13)))
    }
}

struct SwitchRow: View {
    let title: String
    var help: String?
    @Binding var isOn: Bool

    init(_ title: String, help: String? = nil, _ isOn: Binding<Bool>) {
        (self.title, self.help, self._isOn) = (title, help, isOn)
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let help { Text(help).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .toggleStyle(.switch)
    }
}

struct SliderRow: View {
    let title: String
    var help: String?
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double?
    let low: String
    let high: String
    var shown: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                if let shown { Text(shown).monospacedDigit().foregroundColor(.secondary) }
            }
            if let step { Slider(value: $value, in: range, step: step) } else { Slider(value: $value, in: range) }
            HStack {
                Text(low)
                Spacer()
                Text(high)
            }
            .font(.caption).foregroundColor(.secondary)
            if let help { Text(help).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

extension AppSettings {
    /// A binding to one setting.
    func binding<T>(_ path: WritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(get: { self.values[keyPath: path] }, set: { new in self.change { $0[keyPath: path] = new } })
    }
}

// MARK: - Start

/// The first start: the two choices that matter before anything else, the language and the shortcut.
struct Welcome: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Card(title: L("Welcome! A few quick choices"), subtitle: L("You can change all of them later.")) {
            Picker(L("Language"), selection: settings.binding(\.language)) {
                Text(L("Like the Mac")).tag("system")
                Text("English").tag("en")
                Text("Nederlands").tag("nl")
            }
            .frame(maxWidth: 360)
            SwitchRow(L("Open the search bar with a shortcut"), help: L("With %@ from anywhere. In text, that shortcut then no longer types a space that does not break.", settings.values.search.hotKey.title),
                      settings.binding(\.search.isOn))
            if settings.values.search.isOn {
                Picker(L("Shortcut"), selection: settings.binding(\.search.hotKey)) {
                    ForEach(HotKeyChoice.allCases.filter { $0 != .commandSpace }) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).frame(maxWidth: 520)
            }
            SwitchRow(L("Show My Dock"), help: L("A Dock of Dockiko itself at the bottom of the screen, with your apps. You can try it now and change it on the page My Dock."),
                      Binding(get: { settings.values.myDock.isOn }, set: { on in if on { MyDock.shared.turnOn() } else { settings.change { $0.myDock.isOn = false } } }))
            Text(L("Or pick a look, and My Dock comes on with it:")).font(.callout)
            LooksCard(settings: settings, turnsOn: true)
        }
    }
}

/// Stays at the bottom of the window during the welcome, so "Done" is always in sight.
struct WelcomeBar: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        HStack(spacing: 10) {
            Text(L("Ready? You can change all of this later.")).font(.callout)
            Spacer()
            Button(L("Done")) { settings.change { $0.knowsBasics = true } }.keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 24).padding(.vertical, 12)
        .background(.regularMaterial)
        .overlay(alignment: .top) { Divider() }
    }
}

struct HomePage: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var state: ViewState
    @ObservedObject private var real = RealDock.shared

    var body: some View {
        Hero(title: L("Make your Dock your own."), text: L("Dockiko makes the Dock and searching on your Mac your own: set up the real Dock easily, put a Dock of your own on the screen, and find anything with one shortcut.")) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 104, height: 104)
        }
        if !settings.values.knowsBasics { Welcome(settings: settings) }
        HStack(alignment: .top, spacing: 16) {
            part(.realDock, L("Real Dock"), L("Size, place, hiding faster, empty spaces. Always with a way back."),
                 real.backupDate == nil ? L("Not changed yet") : L("Changed by Dockiko"))
            part(.myDock, L("My Dock"), L("A Dock of your own with themes, folders and animations."),
                 settings.values.myDock.isOn ? L("On") : L("Off"))
            part(.search, L("Search bar"), L("Apps, files, folders and sums, with %@.", settings.values.search.hotKey.title),
                 settings.values.search.isOn ? L("On") : L("Off"))
        }
        if real.backupDate != nil {
            Card(title: L("Back to your old Dock"), subtitle: L("Dockiko kept a copy of your Dock from before its first change. One click puts it back.")) {
                Button(L("Back to my old Dock…")) { if AppDelegate.confirmRestore() { AppDelegate.restoreOldDock() } }.disabled(real.isBusy)
            }
        }
        Card(title: L("Good to know")) {
            VStack(alignment: .leading, spacing: 8) {
                Label(L("Dockiko only uses the settings macOS itself has for the Dock. It never asks you to turn off any security."), systemImage: "lock.shield")
                Label(L("Other app icons are Ikooniko's work: Dockiko shows the icons your apps have."), systemImage: "app.gift")
                Label(L("Dockiko works without internet and counts nothing. Only the daily update check asks GitHub for the newest version; you can turn it off in Settings."), systemImage: "wifi.slash")
            }
            .font(.callout).foregroundColor(.secondary)
        }
        CoffeeNote(dutch: settings.isDutch).frame(maxWidth: .infinity)
    }

    private func part(_ tab: AppTab, _ title: String, _ text: String, _ status: String) -> some View {
        Button { state.tab = tab } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: tab.symbol).font(.system(size: 22, weight: .semibold)).foregroundColor(Color(hex: 0xF26B3A))
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(status).font(.caption.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(Color.primary.opacity(0.07)))
            }
            .padding(18).frame(maxWidth: .infinity, minHeight: 170, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.background.opacity(0.72)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Real Dock

struct RealDockPage: View {
    @ObservedObject var dock: RealDock
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        Hero(title: L("Your real Dock"), text: L("Choose, look at the example, and press Apply. The Dock disappears for a moment while macOS reads the new settings.")) {
            DockPreview(values: dock.draft).frame(width: 260, height: 160)
        }
        HStack(spacing: 10) {
            Button(L("Apply")) { dock.apply() }.disabled(!dock.hasChanges || dock.isBusy)
            Button(L("Undo my choices")) { dock.draft = dock.current }.disabled(!dock.hasChanges || dock.isBusy)
            if dock.isBusy { ProgressView().controlSize(.small) }
            Spacer()
            Button(L("Back to my old Dock…")) { if AppDelegate.confirmRestore() { AppDelegate.restoreOldDock() } }
                .disabled(dock.backupDate == nil || dock.isBusy)
                .help(dock.backupDate == nil ? L("Dockiko keeps a copy of your Dock before its first change.") : "")
        }
        if let message = dock.message { Banner(text: message) { dock.message = nil } }
        if settings.values.myDock.isOn && settings.values.myDock.hidesRealDock {
            Hint(text: L("My Dock takes the place of this Dock now, so it stays hidden. Press ⌥⌘D to show it, and again to hide it."),
                 button: L("Show the real Dock again")) { settings.change { $0.myDock.hidesRealDock = false } }
        }

        Anchor(id: "choices")
        Card(title: L("Ready-made choices"), subtitle: L("One click, and the Dock changes at once. Its place on the screen and your apps stay.")) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(DockChoice.allCases) { choice in
                    let values = choice.values(from: dock.current)
                    let on = values.changes(from: dock.current).isEmpty
                    Button { dock.use(choice) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            DockPreview(values: values).frame(height: 92)
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Color.accent : .clear, lineWidth: 3))
                            Text(choice.title).font(.callout.weight(.semibold))
                            Text(choice.text).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if dock.canUndoChoice { Button(L("Put back")) { dock.undoChoice() } }
        }
        .disabled(dock.isBusy || dock.myDockHides)
        Anchor(id: "size")
        Card(title: L("Size and place")) {
            SliderRow(title: L("Size of the icons"), value: $dock.draft.size, range: RealDockValues.sizes, low: L("Small"), high: L("Big"), shown: "\(Int(dock.draft.size))")
            SwitchRow(L("Make icons bigger under the mouse"), help: L("Called magnification. The icon under your mouse grows."), $dock.draft.magnifies)
            if dock.draft.magnifies {
                SliderRow(title: L("How big"), value: $dock.draft.magnifiedSize, range: RealDockValues.sizes, low: L("Small"), high: L("Big"), shown: "\(Int(dock.draft.magnifiedSize))")
            }
            Picker(L("Place on the screen"), selection: $dock.draft.edge) {
                ForEach(DockEdge.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        Card(title: L("Hiding")) {
            SwitchRow(L("Hide the Dock by itself"), help: L("The Dock goes away, and comes back when you move the mouse to the edge."), $dock.draft.autohide)
            if dock.draft.autohide {
                SliderRow(title: L("Wait before it comes up"), value: $dock.draft.hideDelay, range: 0...2, step: 0.1, low: L("At once"), high: L("2 seconds"),
                          shown: String(format: "%.1f s", dock.draft.hideDelay))
                SliderRow(title: L("Speed of sliding in and out"), value: $dock.draft.hideDuration, range: 0...2, step: 0.1, low: L("Very fast"), high: L("Slow"),
                          shown: dock.draft.hideDuration == 1 ? L("Normal") : String(format: "%.1f×", dock.draft.hideDuration))
                HStack {
                    Button(L("Quick and snappy")) { (dock.draft.hideDelay, dock.draft.hideDuration) = (0, 0.3) }
                    Button(L("Like macOS")) { (dock.draft.hideDelay, dock.draft.hideDuration) = (0.5, 1) }
                }
            }
        }
        .disabled(dock.myDockHides)
        .id("hiding")
        Anchor(id: "windows")
        Card(title: L("Apps and windows")) {
            SwitchRow(L("Show recent apps"), help: L("Apps you used lately, in an extra part of the Dock."), $dock.draft.showsRecents)
            SwitchRow(L("Bounce when an app opens"), $dock.draft.bouncesOnOpen)
            SwitchRow(L("Put windows into their app's icon"), help: dock.myDockHides
                      ? L("On while My Dock takes the place of this Dock: a window you make small goes into its app. Click the app in My Dock to get it back.")
                      : L("A window you make small goes into the icon of its app, not next to the bin."), $dock.draft.minimizeIntoApp)
                .disabled(dock.myDockHides)
            Picker(L("Effect when a window gets small"), selection: $dock.draft.minimizeEffect) {
                ForEach(MinimizeEffect.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        Anchor(id: "spaces")
        Card(title: L("Empty spaces"), subtitle: L("Room between apps, to make groups. A new space comes at the end of your apps; drag it to the right place in the Dock.")) {
            HStack {
                Group {
                    Button(L("Add a big space")) { dock.addSpacer(small: false) }
                    Button(L("Add a small space")) { dock.addSpacer(small: true) }
                }
                .disabled(dock.spacers >= RealDock.maxSpacers)
                .help(dock.spacers >= RealDock.maxSpacers ? L("At most %@ spaces.", "\(RealDock.maxSpacers)") : "")
                Spacer()
                Button(L("Remove all spaces (%@)", "\(dock.spacers)")) { dock.removeSpacers() }.disabled(dock.spacers == 0)
            }
            .disabled(dock.isBusy)
            Text(L("Spaces are added at once; the Dock restarts.")).font(.caption).foregroundColor(.secondary)
        }
    }
}

/// A small screen with the Dock as you chose it.
struct DockPreview: View {
    let values: RealDockValues

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let size = 6 + values.size / 128 * 16
            let count = 6, gap = 3.0
            let length = Double(count) * (size + gap) + 8
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x5A6BD8), Color(hex: 0xB26BD8), Color(hex: 0xFF9A6B)], startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 2)
                Rectangle().fill(.white.opacity(0.35)).frame(height: 8).frame(maxHeight: .infinity, alignment: .top).clipShape(RoundedRectangle(cornerRadius: 12))
                let bar = Group {
                    ForEach(0..<count, id: \.self) { index in
                        let grow = values.magnifies && index == 2 ? 1 + (values.magnifiedSize - values.size) / 128 : 1
                        RoundedRectangle(cornerRadius: size * 0.25)
                            .fill([Color(hex: 0xFFC83D), Color(hex: 0x6FD3FF), Color(hex: 0x34C76A), Color(hex: 0xFF6A3D), Color(hex: 0xB04CF0), Color.white][index])
                            .frame(width: size * max(grow, 1), height: size * max(grow, 1))
                    }
                }
                Group {
                    if values.edge == .bottom { HStack(alignment: .bottom, spacing: gap) { bar } } else { VStack(spacing: gap) { bar } }
                }
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.4)).frame(width: values.edge == .bottom ? length : size + 8, height: values.edge == .bottom ? size + 8 : length),
                            alignment: values.edge == .bottom ? .bottom : values.edge == .left ? .leading : .trailing)
                .opacity(values.autohide ? 0.35 : 1)
                .frame(width: w - 12, height: h - 16, alignment: values.edge == .bottom ? .bottom : values.edge == .left ? .leading : .trailing)
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: values)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - My Dock

/// What My Dock looks like right now, while you change it: the theme and the apps and folders in their order.
struct DockEditorPreview: View {
    @ObservedObject var settings: AppSettings
    /// Other entries to show, such as the result of "Tidy up"; nil: My Dock as it is.
    var entries: [DockEntry]?

    var body: some View {
        if entries == nil {
            bar(34)
        } else {
            // The result of "Tidy up" gets smaller until all of it fits, so nothing falls off without a sign.
            ViewThatFits(in: .horizontal) {
                ForEach([34.0, 28, 22, 17, 13], id: \.self) { row($0) }
                VStack(spacing: 2) {
                    bar(17)
                    Text(L("Scroll sideways to see the rest.")).font(.caption).foregroundColor(.secondary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 62)
            .accessibilityHidden(true)
        }
    }

    private func bar(_ side: Double) -> some View {
        ScrollView(.horizontal, showsIndicators: false) { row(side) }
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }

    private func row(_ side: Double) -> some View {
        let scale = side / 34
        let my = settings.values.myDock
        let dark = DockBackground.isDark(my.theme)
        let shown = entries ?? my.entries
        return HStack(spacing: 8 * scale) {
            ForEach(shown) { entry in
                Group {
                    if entry.isTrash {
                        TrashIcon()
                    } else if let place = entry.place {
                        AppIcon(path: place).opacity(Places.isFolder(place) ? 1 : 0.35)
                    } else if let space = entry.space {
                        if space == .label { Text(entry.name).font(.system(size: max(10 * scale, 7), weight: .semibold)).lineLimit(1).fixedSize().foregroundColor(dark ? .white.opacity(0.85) : .black.opacity(0.7)) }
                        else if space == .line { Rectangle().fill((dark ? Color.white : Color.black).opacity(0.3)).frame(width: max(2 * scale, 1), height: 24 * scale) }
                        else { Color.clear }
                    } else if let path = entry.path {
                        AppIcon(path: path).opacity(Apps.exists(path) ? 1 : 0.35)
                    } else {
                        FolderIcon(entry: entry, side: side, dark: dark)
                    }
                }
                .frame(width: entry.space == nil ? side : entry.space == .line ? 4 * scale : entry.space == .label ? nil : side / 2, height: side)
                .help(entry.title)
            }
            if shown.isEmpty {
                Text(entries == nil ? L("Empty: add apps below.") : L("Empty: tick something to keep.")).font(.callout).foregroundColor(dark ? .white.opacity(0.7) : .black.opacity(0.6)).frame(height: 34)
            }
        }
        .padding(.horizontal, 12 * scale).padding(.vertical, 9 * scale)
        .background(MyDockBackground(my: my, corner: min(14 * my.roundness, 26) * scale))
        .padding(.vertical, 4)
    }
}

/// The apps you have open now that are not in My Dock yet: one click puts them in.
struct OpenNowRow: View {
    let entries: [DockEntry]
    @ObservedObject private var dock = MyDock.shared

    var body: some View {
        let kept = Set(entries.compactMap(\.path))
        let _ = dock.appsChanged
        let open = OpenApps.list.filter { $0.id != Bundle.main.bundleIdentifier }.compactMap(\.path)
            .filter { $0.hasSuffix(".app") && !kept.contains($0) }
        let paths = Array(NSOrderedSet(array: open)) as? [String] ?? open
        if !paths.isEmpty {
            HStack(spacing: 8) {
                Text(L("Open now:")).font(.callout).foregroundColor(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(paths, id: \.self) { path in
                            Button { dock.keep(path) } label: {
                                AppIcon(path: path).frame(width: 26, height: 26)
                                    .overlay(alignment: .bottomTrailing) {
                                        Image(systemName: "plus.circle.fill").font(.system(size: 11)).foregroundStyle(.white, Color.accent)
                                    }
                            }
                            .buttonStyle(.plain)
                            .help(L("Keep %@ in My Dock", Apps.name(of: path)))
                            .accessibilityLabel(L("Keep %@ in My Dock", Apps.name(of: path)))
                        }
                    }
                }
                Button(L("Add all")) { MyDock.shared.add(paths.map { URL(fileURLWithPath: $0) }) }
            }
        }
    }
}

/// What can be put back on the page My Dock. On its own, because My Dock tells about every move of the mouse
/// over it: the whole page would be drawn again each time.
struct PutBackHints: View {
    @ObservedObject private var myDock = MyDock.shared

    var body: some View {
        if let removed = myDock.lastRemoved {
            Hint(text: L("“%@” was removed from My Dock.", removed.entry.title), button: L("Put back")) { myDock.undoRemove() }
        }
        if myDock.canUndoTidy {
            Hint(text: L("My Dock is tidied up."), button: L("Put back as it was")) { myDock.undoTidy() }
        }
    }
}

struct SameEdgeHint: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var real = RealDock.shared

    var body: some View {
        let my = settings.values.myDock
        if my.isOn && !my.hidesRealDock && real.current.autohide && real.current.edge == my.edge {
            Hint(text: L("Your real Dock also hides at this edge, so it can slide over My Dock. Let Dockiko hide it, or choose another place."),
                 button: L("Hide the real Dock")) { settings.change { $0.myDock.hidesRealDock = true } }
        }
    }
}

struct MyDockPage: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var state = ViewState.shared
    @Local private var openFolder: UUID?

    /// One of the two own colours, as a colour well can change it.
    private func ownColour(_ key: WritableKeyPath<MatchedLook, UInt32>) -> Binding<Color> {
        Binding(get: { Color(hex: settings.values.myDock.own[keyPath: key]) }, set: { colour in
            guard let rgb = NSColor(colour).usingColorSpace(.sRGB) else { return }
            let hex = UInt32((rgb.redComponent * 255).rounded()) << 16 | UInt32((rgb.greenComponent * 255).rounded()) << 8 | UInt32((rgb.blueComponent * 255).rounded())
            settings.change { prefs in
                var look = prefs.myDock.own
                look[keyPath: key] = hex
                prefs.myDock.own = .own(top: look.top, bottom: look.bottom)
            }
        })
    }

    var body: some View {
        let my = settings.values.myDock
        Hero(title: L("My Dock"), text: L("A Dock of Dockiko itself, at the edge of the screen. With themes, folders like \"Work\" or \"Games\", and gentle animations. It works next to the real Dock, or in its place."),
             colours: [Color(hex: 0xFFD27A), Color(hex: 0xFF9F6B), Color(hex: 0xF0788C)]) {
            Toggle("", isOn: Binding(get: { my.isOn }, set: { on in if on { MyDock.shared.turnOn() } else { settings.change { $0.myDock.isOn = false } } }))
                .toggleStyle(.switch).controlSize(.large).labelsHidden().accessibilityLabel(L("My Dock"))
        }
        Anchor(id: "looks")
        Card(title: L("Ready-made looks"), subtitle: L("A whole style with one click: theme, shape and effect. Your apps stay as they are.")) {
            LooksCard(settings: settings)
        }
        Anchor(id: "theme")
        Card(title: L("Theme"), subtitle: L("The search bar gets the same theme.")) {
            HStack(spacing: 12) {
                ForEach(DockTheme.allCases.filter { $0 != .match || my.match != nil }) { theme in
                    let on = my.theme == theme
                    Button { settings.change { $0.myDock.theme = theme } } label: {
                        VStack(spacing: 6) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0x8A8FA8).opacity(0.35))
                                HStack(spacing: 5) {
                                    // On a light theme the white blocks need an edge, or they disappear.
                                    ForEach(0..<4, id: \.self) { _ in
                                        RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.9)).frame(width: 14, height: 14)
                                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.black.opacity(DockBackground.isDark(theme) ? 0 : 0.22), lineWidth: 1))
                                    }
                                }
                                .padding(.horizontal, 9).padding(.vertical, 7)
                                .background(DockBackground(theme: theme, corner: 10))
                            }
                            .frame(height: 64)
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Color.accent : Color.primary.opacity(0.12), lineWidth: on ? 3 : 1))
                            Text(theme.title).font(.caption.weight(on ? .semibold : .regular))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).frame(maxWidth: .infinity)
                    .accessibilityLabel(theme.title).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if my.theme == .own {
                HStack(spacing: 18) {
                    ColorPicker(L("Top"), selection: ownColour(\.top), supportsOpacity: false)
                    ColorPicker(L("Bottom"), selection: ownColour(\.bottom), supportsOpacity: false)
                    if let match = my.match {
                        Button(L("Start from the match")) { settings.change { $0.myDock.own = .own(top: match.top, bottom: match.bottom) } }
                            .help(L("Takes the colours of Find match, so you can change them a little."))
                    }
                }
                Text(L("Your own two colours, from top to bottom. The search bar gets them too.")).font(.caption).foregroundColor(.secondary)
            }
            if my.theme == .wallpaper {
                Text(L("Takes the colour of your wallpaper, also a Velieko wallpaper, and changes along with it.")).font(.caption).foregroundColor(.secondary)
            }
            HStack(spacing: 12) {
                Button { MyDock.shared.findMatch() } label: { Label(L("Find match"), systemImage: "sparkle.magnifyingglass") }
                    .help(L("Colours from your wallpaper. Click again for another idea."))
                if my.match != nil {
                    Button { MyDock.shared.removeMatch() } label: { Label(L("Remove match"), systemImage: "trash") }
                        .help(L("The Match theme goes away. Find match makes a new one."))
                }
                if my.theme == .match {
                    Toggle(L("Change along with the wallpaper"), isOn: settings.binding(\.myDock.followsWallpaper)).toggleStyle(.switch)
                }
            }
            Text(L("Find match looks at the colours of your wallpaper, also a Velieko wallpaper, and makes a theme for My Dock and the search bar. Every click shows another idea."))
                .font(.caption).foregroundColor(.secondary)
            ResetButton {
                settings.change { prefs in
                    let d = MyDockSettings()
                    (prefs.myDock.theme, prefs.myDock.own, prefs.myDock.followsWallpaper) = (d.theme, d.own, d.followsWallpaper)
                }
            }
        }
        Anchor(id: "edit")
        Card(title: L("Edit My Dock"), subtitle: L("Drag to change the order, also of Finder and the Trash. You can also drop apps on My Dock itself.")) {
            DockEditorPreview(settings: settings)
            OpenNowRow(entries: my.entries)
            PutBackHints()
            HStack(spacing: 12) {
                Button { state.showsTidy = true } label: { Label(L("Tidy up my Dock…"), systemImage: "wand.and.stars") }
                    .disabled(my.entries.isEmpty)
                Text(L("Tick what stays, and Dockiko puts it in order for you.")).font(.caption).foregroundColor(.secondary)
            }
            List {
                ForEach(my.entries) { entry in entryRow(entry) }
                    .onMove { from, to in settings.change { $0.myDock.entries.move(fromOffsets: from, toOffset: to) } }
            }
            .listStyle(.inset(alternatesRowBackgrounds: true))
            .frame(height: min(max(Double(my.entries.count) * 44 + Double(openFolderHeight), 120), 420))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            HStack {
                Button(L("Add apps…")) { if let urls = Self.chooseApps() { MyDock.shared.add(urls) } }
                Button(L("New folder")) { settings.change { $0.myDock.entries.append(.folder(L("Folder"))) } }
                    .disabled(my.entries.count >= MyDockSettings.maxEntries)
                Menu(L("Add a folder of the Mac")) {
                    ForEach(Places.suggestions.filter(Places.isFolder), id: \.self) { folder in
                        Button(FileManager.default.displayName(atPath: folder)) { MyDock.shared.add([URL(fileURLWithPath: folder)]) }
                            .disabled(my.entries.contains { $0.place == folder })
                    }
                    Divider()
                    Button(L("Choose a folder…")) { if let url = Self.chooseFolder() { MyDock.shared.add([url]) } }
                    Divider()
                    Button(L("Trash")) { MyDock.shared.addTrash() }
                        .disabled(my.entries.contains(where: \.isTrash))
                }
                .fixedSize()
                .disabled(my.entries.count >= MyDockSettings.maxEntries)
                .help(L("A folder such as Downloads: click it in My Dock to see its files."))
                Menu(L("Add a space")) {
                    ForEach(SpaceKind.allCases) { kind in Button(kind.title) { MyDock.shared.addSpace(kind, name: kind == .label ? L("Group") : "") } }
                }
                .fixedSize()
                .disabled(my.entries.count >= MyDockSettings.maxEntries)
                .help(L("Room between apps, to make groups. It comes at the end; drag it to its place."))
                Spacer()
                Button(L("Start again…")) {
                    if Self.confirmStartAgain() { MyDock.shared.startAgain() }
                }
                .help(L("Start again with the apps of the real Dock"))
            }
            Divider()
            HStack {
                Button { MyDock.shared.exportDock() } label: { Label(L("Save My Dock in a file…"), systemImage: "square.and.arrow.down") }
                Button { MyDock.shared.importDock() } label: { Label(L("Import a Dock…"), systemImage: "square.and.arrow.up") }
                Spacer()
            }
            Text(L("A Dock file holds your apps, folders and look, to keep or to share. It holds nothing else of your Mac."))
                .font(.caption).foregroundColor(.secondary)
            Divider()
            SwitchRow(L("Lock My Dock"), help: L("Nothing is added, removed or moved by accident on My Dock itself: dropping apps and Remove are off there. Here you can still change everything."),
                      settings.binding(\.dockLocked))
        }
        ProfilesCard(settings: settings).id("profiles")
        Anchor(id: "look")
        Card(title: L("Look and feel")) {
            Picker(L("Place on the screen"), selection: settings.binding(\.myDock.edge)) {
                ForEach(DockEdge.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            if NSScreen.screens.count > 1 || my.everyScreen {
                SwitchRow(L("On every screen"), help: L("Each screen gets its own My Dock, with the same apps and look."), settings.binding(\.myDock.everyScreen))
                if !my.everyScreen {
                    Picker(L("Screen"), selection: settings.binding(\.myDock.screen)) {
                        Text(L("Main screen")).tag(String?.none)
                        ForEach(NSScreen.screens.filter { !$0.key.isEmpty }, id: \.key) { screen in Text(screen.localizedName).tag(Optional(screen.key)) }
                    }
                    .frame(maxWidth: 420)
                }
            }
            SliderRow(title: L("Size of the icons"), value: settings.binding(\.myDock.iconSize), range: MyDockSettings.sizes, low: L("Small"), high: L("Big"), shown: "\(Int(my.iconSize))")
            Picker(L("Under the mouse"), selection: settings.binding(\.myDock.underMouse)) {
                ForEach(HoverEffect.allCases) { Text($0.title).tag($0) }
            }
            .frame(maxWidth: 360)
            .help(L("What an icon does when the mouse goes over it: bigger like the real Dock, rise, a wave through its neighbours, tilt or light up."))
            SwitchRow(L("Names under the icons"), settings.binding(\.myDock.showsNames))
            HStack(spacing: 12) {
                Picker(L("When an app opens"), selection: settings.binding(\.myDock.openEffect)) {
                    ForEach(OpenEffect.allCases) { Text($0.title).tag($0) }
                }
                .frame(maxWidth: 360)
                Button(L("Show me")) { MyDock.shared.showOpenEffect() }
                    .disabled(!my.isOn || my.openEffect == .none)
                    .help(my.isOn ? L("Plays it on the first app of My Dock.") : L("Turn on My Dock to see it."))
            }
            Text(L("When the Mac is set to reduce motion, only Glow plays.")).font(.caption).foregroundColor(.secondary)
            SwitchRow(L("Also show open apps"), help: L("Apps that are open but not in My Dock come after a thin line."), settings.binding(\.myDock.showsRunning))
            SwitchRow(L("Hide My Dock automatically"), help: L("My Dock slides away over the edge, and comes back when you move the mouse to that edge."),
                      Binding(get: { my.autoHides }, set: { MyDock.shared.setAutoHides($0) }))
            SwitchRow(L("Hide the real Dock"), help: L("The real Dock hides and no longer comes up at the edge, so My Dock takes its place. Press ⌥⌘D to show it, and again to hide it. Windows you make small go into their app in My Dock. Turn this off, or quit Dockiko, and it comes back as it was."), settings.binding(\.myDock.hidesRealDock))
            SameEdgeHint(settings: settings)
            HStack(spacing: 12) {
                Picker(L("Show and hide My Dock with"), selection: settings.binding(\.myDockKey)) {
                    ForEach(MyDockKey.allCases) { Text($0.title).tag($0) }
                }
                .frame(maxWidth: 420)
                if settings.values.myDockKey != .off && HotKey.myDock.isTaken {
                    Label(L("Another app already uses this shortcut. Choose another one."), systemImage: "exclamationmark.triangle.fill").foregroundColor(.orange).font(.callout)
                }
            }
            ResetButton {
                settings.change { prefs in
                    let d = MyDockSettings()
                    (prefs.myDock.edge, prefs.myDock.iconSize, prefs.myDock.magnifies, prefs.myDock.showsNames) = (d.edge, d.iconSize, d.magnifies, d.showsNames)
                    prefs.myDock.hover = d.hover
                    (prefs.myDock.openEffect, prefs.myDock.showsRunning, prefs.myDock.autoHides) = (d.openEffect, d.showsRunning, d.autoHides)
                    (prefs.myDock.everyScreen, prefs.myDock.screen) = (d.everyScreen, d.screen)
                    prefs.myDockKey = .off
                }
            }
            Divider()
            MoreLookCard(settings: settings)
            Text(L("Tip: right-click My Dock itself to change the look, the profile or the size without this window."))
                .font(.caption).foregroundColor(.secondary)
        }
    }

    private var openFolderHeight: Int {
        guard let openFolder, let folder = settings.values.myDock.entries.first(where: { $0.id == openFolder }) else { return 0 }
        return 60 + folder.apps.count * 30
    }

    @ViewBuilder private func entryRow(_ entry: DockEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                if entry.isTrash {
                    TrashIcon().frame(width: 28, height: 28)
                    Text(L("Trash"))
                    Text(L("Drop files on it to throw them away")).font(.caption).foregroundColor(.secondary)
                } else if let place = entry.place {
                    AppIcon(path: place).frame(width: 28, height: 28)
                    Text(entry.name)
                    Text(Places.isFolder(place) ? (place as NSString).abbreviatingWithTildeInPath : L("(not found)")).font(.caption).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle)
                } else if entry.space == .label {
                    Image(systemName: "textformat").font(.system(size: 16)).foregroundColor(.secondary).frame(width: 28)
                    TextField(L("Name of the label"), text: Binding(get: { entry.name }, set: { new in rename(entry.id, String(new.prefix(30))) }))
                        .textFieldStyle(.roundedBorder).frame(maxWidth: 200)
                    Text(L("Label")).foregroundColor(.secondary)
                } else if let space = entry.space {
                    Image(systemName: space == .line ? "line.diagonal" : "arrow.left.and.right").font(.system(size: 16)).foregroundColor(.secondary).frame(width: 28)
                    Text(space.title).foregroundColor(.secondary)
                } else if let path = entry.path {
                    AppIcon(path: path).frame(width: 28, height: 28)
                    Text(entry.name)
                    if !Apps.exists(path) { Text(L("(not found)")).foregroundColor(.secondary) }
                } else {
                    FolderIcon(entry: entry, side: 28, dark: false).frame(width: 28, height: 28)
                    TextField(L("Name of the folder"), text: Binding(get: { entry.name }, set: { new in rename(entry.id, String(new.prefix(40))) }))
                        .textFieldStyle(.roundedBorder).frame(maxWidth: 200)
                    Text(entry.apps.count == 1 ? L("1 app") : L("%@ apps", "\(entry.apps.count)")).foregroundColor(.secondary)
                    Button(openFolder == entry.id ? L("Done") : L("Change")) { openFolder = openFolder == entry.id ? nil : entry.id }
                }
                Spacer()
                Button { MyDock.shared.remove(entry.id) } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless).help(L("Remove from My Dock")).accessibilityLabel(L("Remove from My Dock"))
            }
            if entry.isFolder, openFolder == entry.id {
                ForEach(entry.apps, id: \.self) { path in
                    HStack {
                        AppIcon(path: path).frame(width: 20, height: 20)
                        Text(Apps.name(of: path)).font(.callout)
                        Spacer()
                        Button { changeFolder(entry.id) { $0.removeAll { $0 == path } } } label: { Image(systemName: "xmark.circle") }.buttonStyle(.borderless)
                            .accessibilityLabel(L("Remove from the folder"))
                    }
                    .padding(.leading, 38)
                }
                Button(L("Add apps to this folder…")) {
                    if let urls = Self.chooseApps() {
                        changeFolder(entry.id) { apps in for url in urls where !apps.contains(url.path) && apps.count < 200 { apps.append(url.path) } }
                    }
                }
                .padding(.leading, 38)
            }
        }
        .padding(.vertical, 3)
    }

    private func rename(_ id: UUID, _ name: String) {
        settings.change { prefs in if let i = prefs.myDock.entries.firstIndex(where: { $0.id == id }) { prefs.myDock.entries[i].name = name } }
    }

    private func changeFolder(_ id: UUID, _ body: (inout [String]) -> Void) {
        settings.change { prefs in if let i = prefs.myDock.entries.firstIndex(where: { $0.id == id }) { body(&prefs.myDock.entries[i].apps) } }
    }

    static func confirmStartAgain() -> Bool {
        let alert = NSAlert()
        alert.messageText = L("Start again with the apps of the real Dock?")
        alert.informativeText = L("My Dock gets the apps of your real Dock again. Your folders and own apps in My Dock go away; the look stays.")
        alert.addButton(withTitle: L("Start again"))
        alert.addButton(withTitle: L("Cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    static func chooseFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser
        panel.prompt = L("Add")
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func chooseApps() -> [URL]? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = L("Add")
        return panel.runModal() == .OK ? panel.urls : nil
    }
}

// MARK: - Search bar

struct SearchPage: View {
    @ObservedObject var settings: AppSettings
    @Local private var taken = false

    var body: some View {
        let s = settings.values.search
        Hero(title: L("Search bar"), text: L("Press %@ anywhere: find apps, files and folders, do a quick sum, or open an app of the family. In the same theme as My Dock.", s.hotKey.title),
             colours: [Color(hex: 0xFFE7A0), Color(hex: 0xFFC27A), Color(hex: 0xFF9F80)]) {
            VStack(spacing: 10) {
                Toggle("", isOn: settings.binding(\.search.isOn)).toggleStyle(.switch).controlSize(.large).labelsHidden().accessibilityLabel(L("Search bar"))
                Button(L("Try it")) { Search.shared.show() }.disabled(!s.isOn)
            }
        }
        Anchor(id: "shortcut")
        Card(title: L("Shortcut")) {
            Picker(L("Open the search bar with"), selection: settings.binding(\.search.hotKey)) {
                ForEach(HotKeyChoice.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            if taken {
                Label(L("Another app already uses this shortcut. Choose another one."), systemImage: "exclamationmark.triangle.fill").foregroundColor(.orange).font(.callout)
            }
            if s.hotKey == .optionSpace {
                Text(L("Good to know: in text, %@ normally types a space that does not break. While Dockiko uses it, that space is gone.", s.hotKey.title)).font(.caption).foregroundColor(.secondary)
            }
            if s.hotKey == .commandSpace {
                Text(L("⌘ Space only works for Dockiko after you turned it off for Spotlight, see below.")).font(.caption).foregroundColor(.orange)
            }
            ResetButton {
                settings.change { prefs in
                    let d = SearchSettings()
                    (prefs.search.isOn, prefs.search.hotKey, prefs.search.searchesFiles) = (d.isOn, d.hotKey, d.searchesFiles)
                }
            }
        }
        .onAppear { taken = HotKey.shared.isTaken }
        .onChange(of: s.hotKey) { _ in DispatchQueue.main.async { taken = HotKey.shared.isTaken } }
        Anchor(id: "finds")
        Card(title: L("What it finds")) {
            SwitchRow(L("Files and folders"), help: L("In your home folder, through the index macOS already keeps. Apps, sums and quick actions are always on."), settings.binding(\.search.searchesFiles))
            Text(L("Sums: type for example 12*4+3, 20% or (5+3)/2. Return copies the answer.")).font(.caption).foregroundColor(.secondary)
            Text(L("Quick actions: type \"dock\", or the name of an app of the family such as Velieko or Curviko.")).font(.caption).foregroundColor(.secondary)
            Button(L("Forget the apps I opened lately")) { settings.change { $0.search.recent = [] } }.disabled(s.recent.isEmpty)
        }
        Anchor(id: "spotlight")
        Card(title: L("And Spotlight itself?"), subtitle: L("macOS does not let other apps change how Spotlight looks: its colours, size and place are fixed. That is why Dockiko has a search bar of its own, with themes and Find match. In System Settings you can choose what Spotlight shows, and which folders it skips.")) {
            Button(L("Open Spotlight settings")) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Spotlight-Settings.extension") { NSWorkspace.shared.open(url) }
            }
        }
        Anchor(id: "commandspace")
        Card(title: L("Use ⌘ Space for Dockiko"), subtitle: L("⌘ Space belongs to Spotlight. Dockiko never changes that by itself, but you can do it in three steps:")) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("1. Open System Settings → Keyboard → Keyboard Shortcuts → Spotlight."))
                Text(L("2. Turn off \"Show Spotlight search\"."))
                Text(L("3. Choose ⌘ Space above."))
            }
            .font(.callout)
            HStack {
                Button(L("Open keyboard settings")) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") { NSWorkspace.shared.open(url) }
                }
                Text(L("To undo it: turn Spotlight's shortcut on again.")).font(.caption).foregroundColor(.secondary)
            }
        }
    }
}

// MARK: - Settings

struct SettingsPage: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject private var updates = Updates.shared
    @Local private var login = LoginItem.isOn
    @Local private var loginProblem: String?

    var body: some View {
        Anchor(id: "general")
        Card(title: L("General")) {
            Picker(L("Language"), selection: settings.binding(\.language)) {
                Text(L("Like the Mac")).tag("system")
                Text("English").tag("en")
                Text("Nederlands").tag("nl")
            }
            .frame(maxWidth: 360)
            SwitchRow(L("Open at login"), Binding(get: { login }, set: { on in
                loginProblem = LoginItem.set(on)
                login = LoginItem.isOn
            }))
            if let loginProblem { Text(loginProblem).font(.caption).foregroundColor(.orange) }
            SwitchRow(L("Icon in the menu bar"), help: L("Without it, open Dockiko again to get to this window."), settings.binding(\.showsMenuIcon))
            SwitchRow(L("Calm mode"), help: L("For older Macs: My Dock and the search bar without animations and without blur. Lighter on the Mac and its battery."),
                      settings.binding(\.calm))
        }
        Anchor(id: "style")
        Card(title: L("App style"), subtitle: L("How this window looks: the same nine themes as the other apps of the family. Nuviko can set them all at once.")) {
            AppStylePicker(settings: settings)
            HStack {
                Picker(L("Light or dark"), selection: settings.binding(\.uiAppearance)) {
                    ForEach(UIAppearance.allCases) { Text($0.title).tag($0) }
                }
                .frame(maxWidth: 300)
                Picker(L("Effect"), selection: settings.binding(\.uiEffect)) {
                    ForEach(UIEffect.allCases) { Text($0.title).tag($0) }
                }
                .frame(maxWidth: 300)
            }
            ResetButton {
                settings.change { prefs in
                    let d = Preferences()
                    (prefs.uiTheme, prefs.uiEffect, prefs.uiAppearance) = (d.uiTheme, d.uiEffect, d.uiAppearance)
                }
            }
        }
        Anchor(id: "backups")
        BackupsCard()
        Anchor(id: "updates")
        Card(title: L("Updates")) {
            OfflineNotice(.updates, dutch: settings.isDutch)
            SwitchRow(L("Check once a day"), help: L("Only the question \"what is the newest version?\" goes to GitHub. Nothing about you or your Mac."), settings.binding(\.checksForUpdates))
            HStack {
                Button(L("Check now")) { updates.checkNow() }.disabled(updates.isUpdating)
                if let release = updates.available {
                    Button(L("Install version %@", release.version)) { updates.install() }.disabled(updates.isUpdating)
                }
                if let note = updates.note { Text(note).font(.callout).foregroundColor(.secondary) }
            }
        }
        Anchor(id: "about")
        Card(title: L("About Dockiko")) {
            Text("Dockiko \(AppInfo.version) (\(AppInfo.build)) · " + L("Beta")).font(.callout)
            Text(L("Dockiko is free and part of the Catelixs family. All source code is on GitHub. No account, no tracking, nothing is counted.")).font(.callout).foregroundColor(.secondary)
            HStack {
                Button(L("Report a problem…")) { NSWorkspace.shared.open(ProblemReport.url) }
                Button(L("More apps…")) { NuvikoFamily.show(dutch: settings.isDutch) }
                CoffeeButton(dutch: settings.isDutch)
                Button(L("Show settings folder")) {
                    try? FileManager.default.createDirectory(at: AppInfo.home, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(AppInfo.home)
                }
            }
        }
    }
}

// MARK: - Profiles

/// Switch between saved versions of My Dock, for example Work and Free time.
struct ProfilesCard: View {
    @ObservedObject var settings: AppSettings
    @Local private var editing: UUID?

    var body: some View {
        let s = settings.values
        Card(title: L("Profiles"), subtitle: L("Switch between Docks, for example Work and Free time. Each profile keeps its own apps, folders and look; changes go into the profile in use.")) {
            if s.profiles.isEmpty {
                Button { addProfile() } label: { Label(L("Save this Dock as a profile…"), systemImage: "plus.rectangle.on.rectangle") }
            } else {
                HStack(spacing: 8) {
                    ForEach(s.profiles) { profile in
                        let on = profile.id == s.activeProfile
                        Button { settings.change { Profiles.use(profile.id, in: &$0) } } label: {
                            Text(profile.name).lineLimit(1)
                                .font(.callout.weight(on ? .semibold : .regular))
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Capsule().fill(on ? Color.accent.opacity(0.25) : Color.primary.opacity(0.07)))
                                .overlay(Capsule().strokeBorder(on ? Color.accent : .clear, lineWidth: 1.5))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(profile.name).accessibilityAddTraits(on ? .isSelected : [])
                        .help(on ? L("In use") : L("Use this profile"))
                    }
                }
                HStack {
                    Button(L("New profile…")) { addProfile() }.disabled(s.profiles.count >= Profiles.max)
                    if let active = s.profiles.first(where: { $0.id == s.activeProfile }) {
                        Button(L("Rename…")) {
                            if let name = Profiles.askName(title: L("New name for this profile"), button: L("Rename"), name: active.name) {
                                settings.change { Profiles.rename(active.id, to: name, in: &$0) }
                            }
                        }
                        Button(L("Remove profile")) { settings.change { Profiles.remove(active.id, in: &$0) } }
                            .help(L("Only the profile goes; My Dock stays as it is."))
                    }
                    Spacer()
                }
                Text(L("Also from the menu bar icon and the search bar: type the name of a profile.")).font(.caption).foregroundColor(.secondary)
                Divider()
                SwitchRow(L("Switch profiles by themselves"), help: L("For example Work from 9 to 5, or Games while a game is in front. A profile you choose yourself stays until another app comes in front or the time changes. Dockiko only looks at which app is in front and what time it is; nothing is kept or counted."),
                          settings.binding(\.autoProfiles))
                if s.autoProfiles {
                    ForEach(s.profiles) { profile in
                        HStack {
                            Text(profile.name).frame(minWidth: 90, alignment: .leading)
                            Text(ProfileRuleEditor.summary(profile.rule)).font(.callout).foregroundColor(.secondary).lineLimit(1)
                            Spacer()
                            Button(L("Change…")) { editing = profile.id }
                                .popover(isPresented: Binding(get: { editing == profile.id }, set: { if !$0 { editing = nil } })) {
                                    ProfileRuleEditor(settings: settings, id: profile.id)
                                }
                        }
                    }
                    Picker(L("When nothing fits"), selection: settings.binding(\.otherwiseProfile)) {
                        Text(L("Stay with the profile in use")).tag(UUID?.none)
                        ForEach(s.profiles) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .frame(maxWidth: 420)
                }
            }
        }
    }

    private func addProfile() {
        let first = settings.values.profiles.isEmpty
        guard let name = Profiles.askName(title: first ? L("Save this Dock as a profile") : L("New profile"), button: L("Save"),
                                          name: first ? L("Work") : "",
                                          text: first ? L("For example Work, Games or Free time.") : L("The new profile starts as a copy of this Dock. Change it after, for example Games or Free time.")) else { return }
        settings.change { Profiles.add(name, in: &$0) }
    }
}

// MARK: - Apply bar

/// Stays at the bottom of the Real Dock page while there are choices to apply, so nobody has to scroll back up.
struct ApplyBar: View {
    @ObservedObject var dock: RealDock

    var body: some View {
        if dock.hasChanges {
            HStack(spacing: 10) {
                Image(systemName: "slider.horizontal.3").foregroundColor(.secondary)
                Text(L("You changed something. Apply it to the real Dock?")).font(.callout)
                Spacer()
                if dock.isBusy { ProgressView().controlSize(.small) }
                Button(L("Undo my choices")) { dock.draft = dock.current }.disabled(dock.isBusy)
                Button(L("Apply")) { dock.apply() }.keyboardShortcut(.defaultAction).disabled(dock.isBusy)
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
            .background(.regularMaterial)
            .overlay(alignment: .top) { Divider() }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

/// The daily copies of the settings, to put one back.
struct BackupsCard: View {
    @ObservedObject private var settings = AppSettings.shared
    @Local private var copies: [(date: Date, url: URL)] = []

    var body: some View {
        Card(title: L("Backups"), subtitle: L("Every day Dockiko keeps a copy of its settings: My Dock, profiles, looks and the search bar. The last %@ days, only on this Mac.", "\(Backups.keep)")) {
            if copies.isEmpty {
                Text(L("No copy yet: the first one comes today.")).font(.callout).foregroundColor(.secondary)
            }
            ForEach(copies, id: \.url) { copy in
                HStack {
                    Image(systemName: "clock.arrow.circlepath").foregroundColor(.secondary)
                    Text(copy.date.formatted(date: .complete, time: .shortened))
                    Spacer()
                    Button(L("Put back…")) { Backups.askRestore(copy.url, date: copy.date) }
                }
            }
            Button(L("Show backups folder")) {
                try? FileManager.default.createDirectory(at: Backups.folder, withIntermediateDirectories: true)
                NSWorkspace.shared.open(Backups.folder)
            }
        }
        .onAppear { copies = Backups.list() }
    }
}

/// When one profile comes by itself: its apps, and a time.
struct ProfileRuleEditor: View {
    @ObservedObject var settings: AppSettings
    let id: UUID

    static func summary(_ rule: ProfileRule) -> String {
        var parts: [String] = []
        if !rule.apps.isEmpty { parts.append(L("with %@", rule.apps.map(name).joined(separator: ", "))) }
        if let from = rule.from, let to = rule.to {
            parts.append(L("from %@ to %@", time(from), time(to)) + (rule.weekdaysOnly ? " " + L("on weekdays") : ""))
        }
        return parts.isEmpty ? L("Only by hand") : parts.joined(separator: " · ")
    }

    static func name(_ bundleID: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID).map { Apps.name(of: $0.path) } ?? bundleID
    }

    static func time(_ minutes: Int) -> String { String(format: "%d:%02d", minutes / 60, minutes % 60) }

    private var rule: ProfileRule { settings.values.profiles.first { $0.id == id }?.rule ?? ProfileRule() }

    private func change(_ body: (inout ProfileRule) -> Void) {
        settings.change { prefs in
            guard let i = prefs.profiles.firstIndex(where: { $0.id == id }) else { return }
            body(&prefs.profiles[i].rule)
        }
    }

    private func add(_ url: URL) {
        guard let bundleID = Bundle(url: url)?.bundleIdentifier else { return }
        change { rule in if !rule.apps.contains(bundleID) && rule.apps.count < ProfileRule.maxApps { rule.apps.append(bundleID) } }
    }

    /// A time as a date of today, for the time picker.
    private func clock(_ key: WritableKeyPath<ProfileRule, Int?>, _ fallback: Int) -> Binding<Date> {
        Binding(get: {
            Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double((rule[keyPath: key] ?? fallback) * 60))
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            change { $0[keyPath: key] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0) }
        })
    }

    var body: some View {
        let r = rule, name = settings.values.profiles.first { $0.id == id }?.name ?? ""
        VStack(alignment: .leading, spacing: 12) {
            Text(L("When does “%@” come by itself?", name)).font(.headline)
            Text(L("While one of these apps is in front:")).font(.callout)
            if r.apps.isEmpty { Text(L("No apps yet.")).font(.caption).foregroundColor(.secondary) }
            ForEach(r.apps, id: \.self) { bundleID in
                HStack {
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) { AppIcon(path: url.path).frame(width: 20, height: 20) }
                    Text(Self.name(bundleID))
                    Spacer()
                    Button { change { $0.apps.removeAll { $0 == bundleID } } } label: { Image(systemName: "xmark.circle") }
                        .buttonStyle(.borderless).accessibilityLabel(L("Remove"))
                }
            }
            Menu(L("Add an app")) {
                let open = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
                ForEach(open, id: \.processIdentifier) { app in
                    if let url = app.bundleURL { Button(app.localizedName ?? Apps.name(of: url.path)) { add(url) } }
                }
                Divider()
                Button(L("Choose an app…")) { MyDockPage.chooseApps()?.forEach(add) }
            }
            .fixedSize()
            .disabled(r.apps.count >= ProfileRule.maxApps)
            Divider()
            Toggle(L("Between two times"), isOn: Binding(get: { r.from != nil }, set: { on in change { $0.from = on ? 9 * 60 : nil; $0.to = on ? 17 * 60 : nil } }))
                .toggleStyle(.switch)
            if r.from != nil {
                HStack {
                    DatePicker(L("From"), selection: clock(\.from, 9 * 60), displayedComponents: .hourAndMinute)
                    DatePicker(L("to"), selection: clock(\.to, 17 * 60), displayedComponents: .hourAndMinute)
                }
                .fixedSize()
                Toggle(L("Only Monday to Friday"), isOn: Binding(get: { r.weekdaysOnly }, set: { on in change { $0.weekdaysOnly = on } }))
            }
            Text(L("An app wins over a time. Times that go past midnight work too.")).font(.caption).foregroundColor(.secondary)
        }
        .padding(18)
        .frame(width: 360)
    }
}
