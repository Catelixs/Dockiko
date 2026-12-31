import AppKit
import SwiftUI
import UniformTypeIdentifiers

// The window, in the calm style of the family: the pages at the left, your Dock at the top, and one short part of the settings at a time.

struct MainView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var state: ViewState
    @Environment(\.colorScheme) private var scheme
    @Local private var searchText = ""

    var body: some View {
        let style = UIStyle(settings.values, dark: scheme == .dark)
        HStack(spacing: 0) {
            Sidebar(state: state, updates: Updates.shared).frame(width: 186)
            VStack(spacing: 0) {
                titleBar
                page
            }
        }
        .overlay(alignment: .topTrailing) { SettingsSearchResults(state: state, text: $searchText) }
        // "Tidy up my Dock": from the My Dock page, the right-click menu of My Dock and the search bar.
        .sheet(isPresented: $state.showsTidy) { TidySheet(settings: settings, isShown: $state.showsTidy) }
        .background(ThemeBackground(style: style).ignoresSafeArea())
        .environment(\.uiStyle, style)
        .familyLook(FamilyLook(accent: Color.accent, onAccent: Color(nsColor: UIStyle.onAccent(settings.values.uiTheme, dark: style.dark))))
        .tint(Color.accent)
        .frame(minWidth: 860, minHeight: 560)
        .ignoresSafeArea()
        // Each page knows the words of the language chosen now.
        .id(settings.values.language)
    }

    /// Your Dock, the parts of the page, and the part that is chosen.
    @ViewBuilder private var page: some View {
            if welcomes {
                scrolling { Welcome(settings: settings) }
                WelcomeBar(settings: settings)
            } else {
                switch state.tab {
                case .myDock: MyDockStage(settings: settings, state: state)
                case .realDock: RealDockStage(dock: RealDock.shared)
                default: EmptyView()
                }
                if !state.tab.sections.isEmpty { SectionBar(state: state) }
                if state.tab == .myDock && state.section == .apps {
                    // The list of apps fills the window and scrolls by itself.
                    VStack(alignment: .leading, spacing: 12) {
                        message
                        MyDockApps(settings: settings).modifier(FoundMark(title: L("Edit My Dock")))
                    }
                    .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 18)
                    .frame(maxWidth: 980, maxHeight: .infinity, alignment: .top)
                } else {
                    scrolling {
                        switch state.tab {
                        case .myDock:
                            switch state.section {
                            case .bar: BarPage(settings: settings)
                            case .icons: IconsPage(settings: settings)
                            case .movement: MovementPage(settings: settings)
                            case .place: PlacePage(settings: settings)
                            default: StylePage(settings: settings)
                            }
                        case .realDock: RealDockPage(dock: RealDock.shared, section: state.section)
                        case .search: SearchPage(settings: settings)
                        case .settings: SettingsPage(settings: settings)
                        }
                    }
                    // Another part of the window starts at its top.
                    .id(state.tab.rawValue + state.section.rawValue)
                }
                if state.tab == .realDock { ApplyBar(dock: RealDock.shared) }
            }
    }

    /// The first start: a few choices in place of the page My Dock.
    private var welcomes: Bool { state.tab == .myDock && !settings.values.knowsBasics }

    @ViewBuilder private var message: some View {
        if let message = state.message { Banner(text: message) { state.message = nil } }
    }

    private func scrolling<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        let page = content()
        // The reader takes the room that is left without asking how long the page is. A scroll view on its own is
        // asked for that first, so the whole page was measured a few times before it showed.
        return GeometryReader { room in
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        message
                        page
                    }
                    .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 24)
                    .frame(maxWidth: 980)
                    .frame(maxWidth: .infinity)
                }
                .frame(width: room.size.width, height: room.size.height)
                .onChange(of: state.scrollTo) { target in if let target { reader.scrollTo(target, anchor: UnitPoint(x: 0.5, y: 0.1)) } }
            }
        }
    }

    /// Says how things stand when that is worth knowing, else the name of the page.
    private var title: String {
        switch state.tab {
        case .myDock: return welcomes ? L("Welcome") : settings.values.myDock.isOn ? L("My Dock") : L("My Dock is off")
        case .search: return settings.values.search.isOn ? L("Search bar") : L("The search bar is off")
        case .realDock, .settings: return state.tab.title
        }
    }

    private var titleBar: some View {
        HStack(spacing: 12) {
            Text(title).familyHeading(25).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            SettingsSearchField(state: state, text: $searchText)
        }
        .padding(.leading, 24).padding(.trailing, 20).padding(.top, 6).frame(height: 58)
    }
}

/// The pages, at the left as in every app of the family.
private struct Sidebar: View {
    @ObservedObject var state: ViewState
    @ObservedObject var updates: Updates
    @Environment(\.uiStyle) private var style

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 7) {
                Text("Dockiko").familyHeading(18).fixedSize()
                Text(L("Beta")).font(.system(size: 10, weight: .semibold)).fixedSize()
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0xFFB347).opacity(0.35)))
            }
            .padding(.horizontal, 10).padding(.top, 46).padding(.bottom, 14)
            ForEach(AppTab.allCases.filter { $0 != .settings }) { item($0) }
            Spacer()
            item(.settings).padding(.bottom, 12)
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
        .background((style.isPlain ? (FamilyColour.app("dockiko") ?? .clear).opacity(style.dark ? 0.05 : 0.10) : Color(nsColor: style.box).opacity(0.6)).ignoresSafeArea())
    }

    private func item(_ tab: AppTab) -> some View {
        let on = state.tab == tab
        return Button { state.show(tab) } label: {
            HStack(spacing: 9) {
                Image(systemName: tab.symbol).font(.system(size: 13, weight: .semibold)).foregroundColor(on ? .accent : .quiet).frame(width: 18)
                Text(tab.title).font(.system(size: 13, weight: on ? .bold : .medium, design: .rounded)).lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                // A new version waits on that page.
                if tab == .settings && updates.available != nil { Circle().fill(Color.accent).frame(width: 8, height: 8).accessibilityLabel(L("Update ready")) }
            }
            .padding(.horizontal, 10).frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? style.chosen : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .explained(tab.text)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Building blocks

/// Puts one part of the settings back as it was at the first start. No question first: one click undoes it.
struct ResetButton: View {
    let action: () -> Void

    var body: some View {
        HStack {
            Spacer()
            Button(L("Back to the standard"), action: action)
                .explained(L("Only the settings in this part change. Your apps, profiles and looks stay."))
                .controlSize(.small)
                .modifier(FoundMark(title: L("Back to the standard"), corner: 12))
        }
    }
}

extension View {
    /// A menu that looks like the quiet buttons next to it; menus do not take over the style of buttons.
    func pillMenu() -> some View {
        menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().tint(.primary)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .padding(.horizontal, 13).frame(minHeight: 28)
            .background(Capsule().fill(Color.primary.opacity(0.085)))
    }
}

struct Card<Content: View>: View {
    var title: String?
    var subtitle: String?
    @ViewBuilder var content: Content
    @Environment(\.uiStyle) private var style

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).familyHeading(15)
                    if let subtitle { Text(subtitle).font(.system(size: 12)).foregroundColor(.quiet).fixedSize(horizontal: false, vertical: true) }
                }
            }
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(style.area())
        .modifier(FoundMark(title: title, corner: 16))
    }
}

/// A part you read once: only its title, until you click it or find it with "Search the settings".
struct FoldCard<Content: View>: View {
    let title: String
    let text: String
    /// Open without a click: what you chose needs what is in it.
    var opens = false
    @ViewBuilder var content: Content
    @Local private var isOpen = false
    @Environment(\.uiStyle) private var style
    @ObservedObject private var found = Found.shared

    var body: some View {
        let shows = isOpen || opens
        VStack(alignment: .leading, spacing: 12) {
            Button { isOpen = !shows } label: {
                HStack {
                    Text(title).familyHeading(15)
                    Spacer()
                    if !opens { Image(systemName: "chevron.right").font(.callout.weight(.semibold)).foregroundColor(.quiet).rotationEffect(.degrees(shows ? 90 : 0)) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(shows ? L("Open") : L("Closed"))
            if shows {
                Text(text).font(.system(size: 12)).foregroundColor(.quiet).fixedSize(horizontal: false, vertical: true)
                content
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(style.area())
        .modifier(FoundMark(title: title, corner: 16))
        .onAppear { if found.titles.contains(title) { isOpen = true } }
        .onChange(of: found.titles) { titles in if titles.contains(title) { isOpen = true } }
    }
}

/// What you rarely need on a page: only a line that says what is in it, until you open it or search for something in it.
struct MoreCards<Content: View>: View {
    let id: AppMore
    /// What is in it, in a few words.
    let text: String
    @ViewBuilder var content: Content
    @ObservedObject private var state = ViewState.shared

    var body: some View {
        let isOpen = state.openMore.contains(id)
        Button { if isOpen { state.openMore.remove(id) } else { state.openMore.insert(id) } } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).rotationEffect(.degrees(isOpen ? 90 : 0))
                Text(L("More")).font(.system(size: 13, weight: .bold, design: .rounded))
                Text(text).font(.system(size: 12)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18).frame(minHeight: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .explained(isOpen ? L("Hides these settings again. What you chose stays.") : L("Shows the settings you rarely need."))
        .accessibilityValue(isOpen ? L("Open") : L("Closed"))
        if isOpen { content }
    }
}

struct Banner: View {
    let text: String
    let close: () -> Void
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "info.circle.fill").foregroundColor(.notice)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: close) { Image(systemName: "xmark").font(.caption.weight(.bold)) }.buttonStyle(.plain).explained(L("Hides this message.")).accessibilityLabel(L("Close"))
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
    /// A second way, such as "Not now".
    var other: String?
    var otherAction: () -> Void = {}
    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "info.circle.fill").foregroundColor(.notice)
            Text(text).font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let other { Button(other, action: otherAction).fixedSize() }
            Button(button, action: action).fixedSize()
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.13)))
    }
}

/// One setting on one line: its name at the left, what you choose at the right. `help` says what it does while the mouse
/// is on it; it cannot be left out, so no setting is without.
struct ControlRow<Content: View>: View {
    let title: String
    var symbol: String?
    let help: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 8) {
            if let symbol { Image(systemName: symbol).foregroundColor(.quiet).frame(width: 20).accessibilityHidden(true) }
            Text(title)
            Spacer(minLength: 12)
            content
        }
        .frame(minHeight: 24)
        .contentShape(Rectangle())
        .explained(help)
        .modifier(FoundMark(title: title))
    }
}

/// A choice from a short list.
struct PickerRow<Value: Hashable, Options: View>: View {
    let title: String
    let help: String
    @Binding var selection: Value
    @ViewBuilder var options: Options

    var body: some View {
        ControlRow(title: title, help: help) {
            Picker(title, selection: $selection) { options }.labelsHidden().frame(width: 220).accessibilityHint(help)
        }
    }
}

struct SwitchRow: View {
    let title: String
    var symbol: String?
    let help: String
    @Binding var isOn: Bool

    init(_ title: String, symbol: String? = nil, help: String, _ isOn: Binding<Bool>) {
        (self.title, self.symbol, self.help, self._isOn) = (title, symbol, help, isOn)
    }

    var body: some View {
        ControlRow(title: title, symbol: symbol, help: help) {
            Toggle(title, isOn: $isOn).toggleStyle(.switch).labelsHidden().controlSize(.small).accessibilityHint(help)
        }
    }
}

/// A number the way people type it.
enum NumberText {
    static func show(_ value: Double, decimals: Int) -> String {
        value.formatted(.number.precision(.fractionLength(0...decimals)).grouping(.never))
    }

    /// "44", "0,5", "0.5" and "44 pt" all work; nil when there is no number in it. Never outside the range.
    static func read(_ text: String, in range: ClosedRange<Double>, decimals: Int) -> Double? {
        let clean = text.prefix(40).filter { !$0.isWhitespace }.replacingOccurrences(of: ",", with: ".")
        let number = clean.prefix { $0.isASCII && ($0.isNumber || $0 == "." || $0 == "-") }
        guard let value = Double(number), value.isFinite else { return nil }
        let step = pow(10, Double(decimals))
        return min(max((value * step).rounded() / step, range.lowerBound), range.upperBound)
    }
}

/// A number you can click and type. Return or leaving the field uses it; Escape leaves it as it was.
struct NumberField: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var decimals = 0
    @Local private var text = ""
    @Local private var isEditing = false
    @FocusState private var focused: Bool

    private var shown: String { NumberText.show(value, decimals: decimals) }

    var body: some View {
        TextField(title, text: Binding(get: { isEditing ? text : shown }, set: { text = $0 }))
            .labelsHidden()
            .textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).monospacedDigit()
            .frame(width: 54)
            .focused($focused)
            .onChange(of: focused) { on in
                if on { text = shown; isEditing = true } else { use() }
            }
            // The slider moved while the field was open: the number follows.
            .onChange(of: value) { new in if isEditing { text = NumberText.show(new, decimals: decimals) } }
            .onSubmit {
                use()
                if focused { isEditing = true }
                // The number is used now: ⌘Z takes back the setting, not the typing.
                NSApp.keyWindow?.firstResponder?.undoManager?.removeAllActions()
            }
            .onExitCommand { text = shown; focused = false }
            .onDisappear { use() }
            .accessibilityLabel(title)
    }

    private func use() {
        guard isEditing else { return }
        isEditing = false
        if text != shown, let new = NumberText.read(text, in: range, decimals: decimals), new != value { value = new }
        text = shown
    }
}

/// A slider with its number: drag it, or type it exactly.
struct SliderRow: View {
    let title: String
    /// A small picture of what the slider changes.
    var symbol: String?
    let help: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var unit = ""
    /// What the number shows for 1: 100 for a percentage.
    var factor = 1.0
    var decimals = 0
    /// How it is in the beginning: a small mark under the slider, that puts it back there.
    var normal: Double?

    private var number: Binding<Double> {
        let step = pow(10, Double(decimals))
        return Binding(get: { value * factor }, set: { new in
            let exact = min(max((new * step).rounded() / step / factor, range.lowerBound), range.upperBound)
            if exact != value { value = exact }
        })
    }

    var body: some View {
        let shown = range.lowerBound * factor...range.upperBound * factor
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol).foregroundColor(.quiet).frame(width: 20).accessibilityHidden(true) }
                Text(title).lineLimit(1).minimumScaleFactor(0.85)
            }
            .frame(width: 220, alignment: .leading)
            Slider(value: number, in: shown).accessibilityLabel(title).accessibilityHint(help)
                .overlay { if let normal { NormalMark(title: title, text: NumberText.show(normal * factor, decimals: decimals) + (unit.isEmpty ? "" : " " + unit),
                                                      place: (normal - range.lowerBound) / (range.upperBound - range.lowerBound), isThere: abs(value - normal) * factor < 0.005) { value = normal } } }
            HStack(spacing: 4) {
                NumberField(title: title, value: number, range: shown, decimals: decimals)
                Text(unit).font(.system(size: 12)).foregroundColor(.quiet).frame(width: 20, alignment: .leading)
            }
        }
        .frame(minHeight: 24)
        // No content shape here: it would cut off the clicks on the mark that hangs just below the row.
        .explained(help)
        .modifier(FoundMark(title: title))
    }
}

extension AppSettings {
    /// A binding to one setting.
    func binding<T>(_ path: WritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(get: { self.values[keyPath: path] }, set: { new in self.change(path) { $0[keyPath: path] = new } })
    }
}

// MARK: - The first start

/// The first start: the two choices that matter before anything else, the language and the shortcut.
struct Welcome: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        HStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Make your Dock your own.")).familyHeading(20)
                Text(L("Dockiko makes the Dock and searching on your Mac your own: set up the Dock of macOS easily, put a Dock of your own on the screen, and find anything with one shortcut."))
                    .font(.system(size: 12)).foregroundColor(.quiet).fixedSize(horizontal: false, vertical: true)
            }
        }
        // The nice part first: one click, and there is a result.
        Card(title: L("Pick a look for your Dock"), subtitle: L("One click, and it is on your screen. You can change everything later.")) {
            LooksGrid(settings: settings, turnsOn: true)
            if settings.values.myDock.isOn {
                Divider()
                SwitchRow(L("Show My Dock"), help: L("Puts My Dock on your screen, or takes it away. Your apps and look stay."), settings.showsMyDock)
                ControlRow(title: L("The Dock of macOS"), help: L("Hides the Dock of macOS so My Dock takes its place; ⌥⌘D shows it again. Turn this off and it comes back as it was.")) {
                    Picker(L("The Dock of macOS"), selection: settings.binding(\.myDock.hidesRealDock)) {
                        Text(L("Keep both")).tag(false)
                        Text(L("My Dock in its place")).tag(true)
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
            }
        }
        Card(title: L("Also handy")) {
            SwitchRow(L("Open the search bar with a shortcut"), help: L("Find apps and files from anywhere with %@.", settings.values.search.hotKey.title),
                      settings.binding(\.search.isOn))
            if settings.values.search.isOn {
                PickerRow(title: L("Shortcut"), help: L("The keys that open the search bar, in every app."), selection: settings.binding(\.search.hotKey)) {
                    ForEach(HotKeyChoice.allCases.filter { $0 != .commandSpace }) { Text($0.title).tag($0) }
                }
            }
            PickerRow(title: L("Language"), help: L("The language of Dockiko. The other apps have their own."), selection: settings.binding(\.language)) { LanguageOptions() }
        }
    }
}

/// After the welcome, one line at a time, and each only once: what someone new does not know yet about My Dock.
struct FirstHints: View {
    enum Kind { case twoDocks, login }

    @ObservedObject var settings: AppSettings
    @Local private var opensAtLogin = LoginItem.isOn

    static func next(_ prefs: Preferences, opensAtLogin: Bool, fromDownload: Bool) -> Kind? {
        guard prefs.knowsBasics, prefs.myDock.isOn else { return nil }
        if !prefs.knowsTwoDocks && !prefs.myDock.hidesRealDock { return .twoDocks }
        // Opened from the disk image it cannot open at login; another message tells that already.
        return prefs.knowsLogin || opensAtLogin || fromDownload ? nil : .login
    }

    var body: some View {
        switch Self.next(settings.values, opensAtLogin: opensAtLogin, fromDownload: AppInfo.isRunningFromDownload) {
        case .twoDocks:
            Hint(text: L("You have two Docks now: My Dock and the one of macOS."), button: L("My Dock in its place"), action: {
                settings.changeQuietly { $0.knowsTwoDocks = true }
                settings.change { $0.myDock.hidesRealDock = true }
            }, other: L("Keep both")) { settings.changeQuietly { $0.knowsTwoDocks = true } }
        case .login:
            Hint(text: L("My Dock is only there while Dockiko is open. Open Dockiko when you log in, so it is there again tomorrow?"), button: L("Open at login"), action: {
                if let problem = LoginItem.set(true) { ViewState.shared.message = problem; return }
                opensAtLogin = LoginItem.isOn
                settings.changeQuietly { $0.knowsLogin = true }
            }, other: L("Not now")) { settings.changeQuietly { $0.knowsLogin = true } }
        case nil: EmptyView()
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
            Button(L("Done")) { settings.endWelcome() }.keyboardShortcut(.defaultAction).buttonStyle(.familyMain).explained(L("Closes the welcome and shows all settings."))
        }
        .padding(.horizontal, 24).padding(.vertical, 12)
        .background(.regularMaterial)
        .overlay(alignment: .top) { Divider() }
    }
}

struct LanguageOptions: View {
    var body: some View {
        Text(L("Like the Mac")).tag("system")
        Text("English").tag("en")
        Text("Nederlands").tag("nl")
    }
}

/// The mark under a slider at its normal place.
private struct NormalMark: View {
    let title: String
    let text: String
    /// 0 is the left end of the slider, 1 the right end.
    let place: Double
    let isThere: Bool
    let action: () -> Void

    var body: some View {
        GeometryReader { room in
            // The middle of the knob never reaches the ends of the slider.
            let knob = 10.0, x = knob + min(max(place, 0), 1) * max(room.size.width - 2 * knob, 0)
            Button(action: action) {
                Capsule().fill(Color.primary.opacity(isThere ? 0.25 : 0.55)).frame(width: 2.5, height: 6)
                    .frame(width: 18, height: 11).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .explained(L("Normal: %@. Click to go back to it.", text))
            .accessibilityLabel(L("%@: back to normal, %@", title, text))
            .position(x: x, y: room.size.height / 2 + 14)
        }
    }
}

extension AppSettings {
    /// My Dock on or off; the first time it gets the apps of the real Dock.
    var showsMyDock: Binding<Bool> {
        Binding(get: { self.values.myDock.isOn }, set: { on in if on { MyDock.shared.turnOn() } else { self.change { $0.myDock.isOn = false } } })
    }
}

// MARK: - The top of the page

/// The parts of a page, one at a time: short, so there is little to scroll.
struct SectionBar: View {
    @ObservedObject var state: ViewState

    var body: some View {
        HStack(spacing: 4) {
            ForEach(state.tab.sections) { section in
                let on = state.section == section
                Button { state.section = section } label: {
                    Text(section.title).font(.system(size: 13, weight: on ? .bold : .medium, design: .rounded)).lineLimit(1).fixedSize()
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(on ? Color.accent.opacity(0.25) : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .explained(section.text)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.horizontal, 24).padding(.top, 12)
        .frame(maxWidth: 980)
    }
}

struct RealDockStage: View {
    @ObservedObject var dock: RealDock

    var body: some View {
        Stage {
            DockPreview(values: dock.draft).frame(width: 200)
                .overlay {
                    // Without a word the pale Dock looks broken.
                    if dock.draft.autohide { Text(L("Hides by itself")).font(.caption.weight(.medium)).foregroundColor(.white).padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(.black.opacity(0.35))) }
                }
        } leading: {
            EmptyView()
        } side: {
            VStack(alignment: .trailing, spacing: 4) {
                Button(L("Back to my old Dock…")) { if AppDelegate.confirmRestore() { AppDelegate.restoreOldDock() } }
                    .disabled(dock.backupDate == nil || dock.isBusy)
                    .explained(dock.backupDate == nil ? L("Dockiko keeps a copy of your Dock before its first change.") : L("Puts the Dock of macOS back as it was before Dockiko changed it. Dockiko asks first."))
                    .modifier(FoundMark(title: L("Back to my old Dock"), corner: 6))
                if dock.backupDate == nil {
                    Text(L("Dockiko has not changed this Dock yet.")).font(.caption).foregroundColor(.quiet)
                        .multilineTextAlignment(.trailing).frame(maxWidth: 170, alignment: .trailing)
                }
            }
        }
    }
}

// MARK: - Real Dock

struct RealDockPage: View {
    @ObservedObject var dock: RealDock
    let section: AppSection
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        if let message = dock.message { Banner(text: message) { dock.message = nil } }
        if settings.values.myDock.isOn && settings.values.myDock.hidesRealDock {
            Hint(text: L("My Dock takes the place of this Dock now, so it stays hidden. Press ⌥⌘D to show it, and again to hide it."),
                 button: L("Show the Dock of macOS again")) { settings.change { $0.myDock.hidesRealDock = false } }
        }
        switch section {
        case .hiding: hiding
        case .windows: windows
        default: size
        }
    }

    @ViewBuilder private var size: some View {
        Card(title: L("Ready-made choices"), subtitle: dock.myDockHides ? L("My Dock takes its place now. Pick one, and the Dock of macOS comes back with it.")
             : L("One click, and the Dock changes at once. Its place on the screen and your apps stay.")) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(DockChoice.allCases) { choice in
                    let values = choice.values(from: dock.current)
                    let on = !dock.myDockHides && values.changes(from: dock.current).isEmpty
                    Button { if dock.myDockHides { dock.askToShow(choice) } else { dock.use(choice) } } label: {
                        VStack(spacing: 5) {
                            DockPreview(values: values).frame(height: 72)
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(on ? Color.accent : .clear, lineWidth: 3))
                            Text(choice.title).font(.caption.weight(on ? .semibold : .regular)).lineLimit(1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .explained(choice.text)
                    .accessibilityHint(choice.text)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if dock.canUndoChoice { Button(L("Put back")) { dock.undoChoice() }.explained(L("The Dock as it was before your last choice here.")) }
        }
        .disabled(dock.isBusy)
        Card {
            SliderRow(title: L("Size of the icons"), symbol: "arrow.up.left.and.arrow.down.right", help: L("How big the icons in the Dock of macOS are, after you press Apply."), value: $dock.draft.size, range: RealDockValues.sizes, unit: "pt", normal: RealDockValues().size)
            SwitchRow(L("Make icons bigger under the mouse"), symbol: "cursorarrow.rays", help: L("The icon under your mouse grows. macOS calls it magnification."), $dock.draft.magnifies)
            if dock.draft.magnifies {
                SliderRow(title: L("How big"), symbol: "plus.magnifyingglass", help: L("How big the icon under your mouse gets."), value: $dock.draft.magnifiedSize, range: RealDockValues.sizes, unit: "pt")
            }
        }
        Card(title: L("Place on the screen")) { EdgeTiles(edge: $dock.draft.edge, id: "real edge") }
    }

    private var hiding: some View {
        Card {
            SwitchRow(L("Hide the Dock by itself"), help: L("The Dock goes away, and comes back when you move the mouse to the edge."), $dock.draft.autohide)
            if dock.draft.autohide {
                SliderRow(title: L("Wait before it comes up"), symbol: "hourglass", help: L("How long the mouse has to be at the edge before the Dock comes. 0 is at once."), value: $dock.draft.hideDelay, range: 0...2, unit: "s", decimals: 1, normal: RealDockValues().hideDelay)
                SliderRow(title: L("Speed of sliding in and out"), symbol: "timer", help: L("How long the sliding takes: 1 is normal, 0 is at once, 2 is twice as slow."), value: $dock.draft.hideDuration, range: 0...2, unit: "×", decimals: 1, normal: RealDockValues().hideDuration)
                HStack {
                    Button(L("Quick and snappy")) { (dock.draft.hideDelay, dock.draft.hideDuration) = (0, 0.3) }.explained(L("The Dock comes at once and slides fast."))
                    Button(L("Like macOS")) { (dock.draft.hideDelay, dock.draft.hideDuration) = (0.5, 1) }.explained(L("The waiting and sliding times macOS starts with."))
                }
            }
        }
        .disabled(dock.myDockHides)
    }

    @ViewBuilder private var windows: some View {
        Card {
            SwitchRow(L("Show recent apps"), help: L("Apps you used lately, in an extra part of the Dock."), $dock.draft.showsRecents)
            SwitchRow(L("Bounce when an app opens"), help: L("The icon of an app jumps up and down while the app opens."), $dock.draft.bouncesOnOpen)
            SwitchRow(L("Put windows into their app's icon"), help: dock.myDockHides
                      ? L("On while My Dock takes the place of this Dock: a window you make small goes into its app. Click the app in My Dock to get it back.")
                      : L("A window you make small goes into the icon of its app, not next to the bin."), $dock.draft.minimizeIntoApp)
                .disabled(dock.myDockHides)
            PickerRow(title: L("Effect when a window gets small"), help: L("How a window slides into the Dock when you click its yellow button."), selection: $dock.draft.minimizeEffect) {
                ForEach(MinimizeEffect.allCases) { Text($0.title).tag($0) }
            }
        }
        MoreCards(id: .windows, text: L("Empty spaces between apps")) {
        Card(title: L("Empty spaces"), subtitle: L("Room between apps, to make groups. A new space comes at the end of your apps; drag it to the right place in the Dock.")) {
            HStack {
                Group {
                    Button(L("Add a big space")) { dock.addSpacer(small: false) }
                    Button(L("Add a small space")) { dock.addSpacer(small: true) }
                }
                .disabled(dock.spacers >= RealDock.maxSpacers)
                .explained(dock.spacers >= RealDock.maxSpacers ? L("At most %@ spaces.", "\(RealDock.maxSpacers)") : L("Spaces are added at once; the Dock restarts."))
                Spacer()
                Button(L("Remove all spaces (%@)", "\(dock.spacers)")) { dock.removeSpacers() }.disabled(dock.spacers == 0).explained(L("Takes every empty space out of the Dock of macOS. Your apps stay."))
            }
            .disabled(dock.isBusy)
        }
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
                Text(L("Open now:")).font(.system(size: 12))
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
                            .explained(L("Keep %@ in My Dock", Apps.name(of: path)))
                            .accessibilityLabel(L("Keep %@ in My Dock", Apps.name(of: path)))
                        }
                    }
                }
                Button(L("Add all")) { MyDock.shared.add(paths.map { URL(fileURLWithPath: $0) }) }.explained(L("Keeps all apps that are open now in My Dock."))
            }
        }
    }
}

/// What can be put back on the page My Dock. On its own, because My Dock tells about every move of the mouse
/// over it: the whole page would be drawn again each time.
struct PutBackHints: View {
    @ObservedObject private var myDock = MyDock.shared

    var body: some View {
        if let removed = myDock.lastRemoved, !myDock.options.entries.contains(where: { $0.id == removed.entry.id }) {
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
            Hint(text: L("The Dock of macOS also hides at this edge, so it can slide over My Dock. Let Dockiko hide it, or choose another place."),
                 button: L("Hide the Dock of macOS")) { settings.change { $0.myDock.hidesRealDock = true } }
        }
    }
}

/// My Dock › Apps: what is in it, in its order.
struct MyDockApps: View {
    @ObservedObject var settings: AppSettings
    @Local private var openFolder: UUID?

    var body: some View {
        let my = settings.values.myDock
        let isFull = my.entries.count >= MyDockSettings.maxEntries
        PutBackHints()
        HStack {
            Button(L("Add apps…")) { if let urls = Self.chooseApps() { MyDock.shared.add(urls) } }.buttonStyle(FamilyButton(isMain: my.entries.isEmpty)).disabled(isFull)
                .explained(L("Choose apps on your Mac to keep in My Dock."))
            Menu(L("Add something else")) {
                Button(L("New folder")) {
                    // Open at once, in sight: an empty folder is only useful with apps in it.
                    let folder = DockEntry.folder(L("Folder"))
                    settings.change { $0.myDock.add(folder) }
                    openFolder = folder.id
                }
                Menu(L("Add a folder of the Mac")) {
                    ForEach(Places.suggestions.filter(Places.isFolder), id: \.self) { folder in
                        Button(FileManager.default.displayName(atPath: folder)) { MyDock.shared.add([URL(fileURLWithPath: folder)]) }
                            .disabled(my.entries.contains { $0.place == folder })
                    }
                    Divider()
                    Button(L("Choose a folder…")) { if let url = Self.chooseFolder() { MyDock.shared.add([url]) } }
                }
                Divider()
                ForEach(SpaceKind.allCases) { kind in Button(kind.title) { MyDock.shared.addSpace(kind, name: kind == .label ? L("Group") : "") } }
                Divider()
                Button(L("Trash")) { MyDock.shared.addTrash() }.disabled(my.entries.contains(where: \.isTrash))
            }
            .pillMenu().disabled(isFull)
            .explained(L("A folder, a line, a label or the Trash."))
            Button { ViewState.shared.showsTidy = true } label: { Label(L("Tidy up…"), systemImage: "wand.and.stars") }
                .disabled(my.entries.isEmpty)
                .explained(L("Tick what stays, and Dockiko puts it in order for you."))
            Spacer()
            Menu {
                Button(L("Save My Dock in a file…")) { MyDock.shared.exportDock() }
                Button(L("Import a Dock…")) { MyDock.shared.importDock() }
                Divider()
                Button(L("Start again…")) { if Self.confirmStartAgain() { MyDock.shared.startAgain() } }
            } label: { Label(L("More"), systemImage: "ellipsis.circle").labelStyle(.titleAndIcon) }
                .pillMenu()
                .explained(L("A Dock file holds your apps, folders and look, to keep or to share. It holds nothing else of your Mac."))
        }
        OpenNowRow(entries: my.entries)
        ScrollViewReader { page in
            List {
                ForEach(my.entries) { entry in entryRow(entry) }
                    .onMove { from, to in settings.change { $0.myDock.entries.move(fromOffsets: from, toOffset: to) } }
            }
            .listStyle(.inset(alternatesRowBackgrounds: false))
            // After the row is there and as high as it gets.
            .onChange(of: openFolder) { id in
                if let id { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { page.scrollTo(id, anchor: .center) } }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        SwitchRow(L("Also show open apps"), help: L("Apps that are open but not in My Dock come after a thin line."), settings.binding(\.myDock.showsRunning))
        Text(L("Drag to change the order, here or on My Dock itself, also of Finder and the Trash. You can drop apps there too.")).font(.caption)
    }

    @ViewBuilder private func entryRow(_ entry: DockEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                if entry.isTrash {
                    TrashIcon().frame(width: 28, height: 28)
                    Text(L("Trash"))
                    Text(L("Drop files on it to throw them away")).font(.caption).foregroundColor(.quiet)
                } else if let place = entry.place {
                    AppIcon(path: place).frame(width: 28, height: 28)
                    Text(entry.name)
                    Text(Places.isFolder(place) ? (place as NSString).abbreviatingWithTildeInPath : L("(not found)")).font(.caption).foregroundColor(.quiet).lineLimit(1).truncationMode(.middle)
                } else if entry.space == .label {
                    Image(systemName: "textformat").font(.system(size: 16)).foregroundColor(.quiet).frame(width: 28)
                    TextField(L("Name of the label"), text: Binding(get: { entry.name }, set: { new in rename(entry.id, String(new.prefix(30))) }))
                        .textFieldStyle(.roundedBorder).frame(maxWidth: 200)
                    Text(L("Label")).foregroundColor(.quiet)
                } else if let space = entry.space {
                    Image(systemName: space == .line ? "line.diagonal" : "arrow.left.and.right").font(.system(size: 16)).foregroundColor(.quiet).frame(width: 28)
                    Text(space.title).foregroundColor(.quiet)
                } else if let path = entry.path {
                    AppIcon(path: path).frame(width: 28, height: 28)
                    Text(entry.name)
                    if !Apps.exists(path) { Text(L("(not found)")).foregroundColor(.quiet) }
                } else {
                    FolderIcon(entry: entry, side: 28, dark: false).frame(width: 28, height: 28)
                    TextField(L("Name of the folder"), text: Binding(get: { entry.name }, set: { new in rename(entry.id, String(new.prefix(40))) }))
                        .textFieldStyle(.roundedBorder).frame(maxWidth: 200)
                    Text(entry.apps.count == 1 ? L("1 app") : L("%@ apps", "\(entry.apps.count)")).foregroundColor(.quiet)
                    Button(openFolder == entry.id ? L("Done") : L("Change")) { openFolder = openFolder == entry.id ? nil : entry.id }
                        .explained(L("Choose which apps are in this folder."))
                }
                Spacer()
                Button { MyDock.shared.remove(entry.id) } label: { Image(systemName: "minus.circle").foregroundColor(.quiet) }
                    .buttonStyle(.borderless).explained(L("Remove from My Dock")).accessibilityLabel(L("Remove from My Dock"))
            }
            if entry.isFolder, openFolder == entry.id {
                ForEach(entry.apps, id: \.self) { path in
                    HStack {
                        AppIcon(path: path).frame(width: 20, height: 20)
                        Text(Apps.name(of: path)).font(.callout)
                        Spacer()
                        Button { changeFolder(entry.id) { $0.removeAll { $0 == path } } } label: { Image(systemName: "xmark.circle").foregroundColor(.quiet) }.buttonStyle(.borderless)
                            .explained(L("Takes the app out of this folder; it stays on your Mac.")).accessibilityLabel(L("Remove from the folder"))
                    }
                    .padding(.leading, 38)
                }
                Button(L("Add apps to this folder…")) {
                    if let urls = Self.chooseApps() {
                        changeFolder(entry.id) { apps in for url in urls where !apps.contains(url.path) && apps.count < 200 { apps.append(url.path) } }
                    }
                }
                .explained(L("Choose apps on your Mac to put in this folder.")).padding(.leading, 38)
                if IkoonikoLink.isInstalled {
                    Button(L("Make an icon in Ikooniko…")) { IkoonikoLink.shared.changeIcon(ofGroup: entry.id) }.explained(L("Opens Ikooniko to give this folder an icon of its own.")).padding(.leading, 38)
                }
            }
        }
        .padding(.vertical, 3)
    }

    private func rename(_ id: UUID, _ name: String) {
        settings.change(\DockEntry.name) { prefs in if let i = prefs.myDock.entries.firstIndex(where: { $0.id == id }) { prefs.myDock.entries[i].name = name } }
    }

    private func changeFolder(_ id: UUID, _ body: (inout [String]) -> Void) {
        settings.change { prefs in if let i = prefs.myDock.entries.firstIndex(where: { $0.id == id }) { body(&prefs.myDock.entries[i].apps) } }
    }

    static func confirmStartAgain() -> Bool {
        let alert = NSAlert()
        alert.messageText = L("Start again with the apps of the Dock of macOS?")
        alert.informativeText = L("My Dock gets the apps of the Dock of macOS again. Your folders and own apps in My Dock go away; the look stays.")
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
        Card {
            SwitchRow(L("Search bar"), help: L("Press %@ anywhere to find apps, files and folders, or do a quick sum.", s.hotKey.title), settings.binding(\.search.isOn))
            PickerRow(title: L("Open the search bar with"), help: L("The keys that open the search bar, in every app."), selection: settings.binding(\.search.hotKey)) {
                ForEach(HotKeyChoice.allCases) { Text($0.title).tag($0) }
            }
            ControlRow(title: L("See how it looks"), help: L("Opens the search bar now. Escape closes it.")) { Button(L("Try it")) { Search.shared.show() }.disabled(!s.isOn) }
            if taken {
                Label(L("Another app already uses this shortcut. Choose another one."), systemImage: "exclamationmark.triangle.fill").foregroundColor(.notice).font(.callout)
            }
            if s.hotKey == .optionSpace {
                Text(L("Good to know: in text, %@ normally types a space that does not break. While Dockiko uses it, that space is gone.", s.hotKey.title)).font(.caption).foregroundColor(.quiet)
            }
            if s.hotKey == .commandSpace {
                Text(L("⌘ Space only works for Dockiko after you turned it off for Spotlight, see below.")).font(.caption).foregroundColor(.notice)
            }
        }
        .onAppear { taken = HotKey.shared.isTaken }
        .onChange(of: s.hotKey) { _ in DispatchQueue.main.async { taken = HotKey.shared.isTaken } }
        Card(title: L("What it finds")) {
            SwitchRow(L("Files and folders"), help: L("Also finds files and folders in your home folder. Apps and sums are always found."), settings.binding(\.search.searchesFiles))
            Text(L("Sums: type for example 12*4+3, 20% or (5+3)/2. Return copies the answer.")).font(.caption).foregroundColor(.quiet)
            Text(L("Quick actions: type \"dock\", or the name of an app of the family such as Velieko or Curviko.")).font(.caption).foregroundColor(.quiet)
            Button(L("Forget the apps I opened lately")) { settings.change { $0.search.recent = [] } }.disabled(s.recent.isEmpty).explained(L("Clears the short list the search bar shows before you type."))
        }
        ResetButton {
            settings.change { prefs in
                let d = SearchSettings()
                (prefs.search.isOn, prefs.search.hotKey, prefs.search.searchesFiles) = (d.isOn, d.hotKey, d.searchesFiles)
            }
        }
        FoldCard(title: L("And Spotlight itself?"), text: L("macOS does not let other apps change how Spotlight looks: its colours, size and place are fixed. That is why Dockiko has a search bar of its own, with themes and Find match. In System Settings you can choose what Spotlight shows, and which folders it skips.")) {
            Button(L("Open Spotlight settings")) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Spotlight-Settings.extension") { NSWorkspace.shared.open(url) }
            }
            .explained(L("Opens System Settings at Spotlight. Dockiko changes nothing there."))
        }
        FoldCard(title: L("Use ⌘ Space for Dockiko"), text: L("⌘ Space belongs to Spotlight. Dockiko never changes that by itself, but you can do it in three steps:"), opens: s.hotKey == .commandSpace) {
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
                .explained(L("Opens System Settings at Keyboard. Dockiko changes nothing there."))
                Text(L("To undo it: turn Spotlight's shortcut on again.")).font(.caption).foregroundColor(.quiet)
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
        Card(title: L("General")) {
            PickerRow(title: L("Language"), help: L("The language of Dockiko. The other apps have their own."), selection: settings.binding(\.language)) { LanguageOptions() }
            SwitchRow(L("Open at login"), help: L("Starts Dockiko when you log in, so My Dock is there right away."), Binding(get: { login }, set: { on in
                loginProblem = LoginItem.set(on)
                login = LoginItem.isOn
            }))
            if let loginProblem { Text(loginProblem).font(.caption).foregroundColor(.notice) }
            SwitchRow(L("Icon in the menu bar"), help: L("The small icon at the top of the screen. Without it, open Dockiko again to get to this window."), settings.binding(\.showsMenuIcon))
            SwitchRow(L("Calm mode"), help: L("Turns animations and blur off in My Dock and the search bar. Lighter for an older Mac and its battery."),
                      settings.binding(\.calm))
        }
        Card(title: L("App style"), subtitle: L("How this window looks: the same nine themes as the other apps of the family. Nuviko can set them all at once.")) {
            AppStylePicker(settings: settings)
            HStack {
                Picker(L("Light or dark"), selection: settings.binding(\.uiAppearance)) {
                    ForEach(UIAppearance.allCases) { Text($0.title).tag($0) }
                }
                .frame(maxWidth: 300).explained(L("This window light, dark, or as your Mac is now."))
                Picker(L("Effect"), selection: settings.binding(\.uiEffect)) {
                    ForEach(UIEffect.allCases) { Text($0.title).tag($0) }
                }
                .frame(maxWidth: 300).explained(L("What moves behind this window, such as snow or stars."))
            }
            ResetButton {
                settings.change { prefs in
                    let d = Preferences()
                    (prefs.uiTheme, prefs.uiEffect, prefs.uiAppearance) = (d.uiTheme, d.uiEffect, d.uiAppearance)
                }
            }
        }
        Card(title: L("Updates")) {
            OfflineNotice(.updates, dutch: settings.isDutch)
            SwitchRow(L("Check once a day"), help: L("Asks GitHub once a day what the newest version is. Nothing about you or your Mac is sent."), settings.binding(\.checksForUpdates))
            HStack {
                Button(L("Check now")) { updates.checkNow() }.disabled(updates.isUpdating).explained(L("Asks GitHub now whether there is a newer version."))
                if let release = updates.available {
                    Button(L("Install version %@", release.version)) { updates.install() }.buttonStyle(.familyMain).disabled(updates.isUpdating).explained(L("Downloads the new version, checks it and opens it. Your settings stay."))
                }
                if let note = updates.note { Text(note).font(.system(size: 12)).foregroundColor(.quiet) }
            }
        }
        Card(title: L("About Dockiko")) {
            Text("Dockiko \(AppInfo.version) (\(AppInfo.build)) · " + L("Beta")).font(.callout)
            Text(L("Dockiko is free and part of the Catelixs family. All source code is on GitHub. No account, no tracking, nothing is counted.")).font(.system(size: 12)).foregroundColor(.quiet)
            VStack(alignment: .leading, spacing: 8) {
                Label(L("Dockiko only uses the settings macOS itself has for the Dock. It never asks you to turn off any security."), systemImage: "lock.shield")
                Label(L("Other app icons are Ikooniko's work: Dockiko shows the icons your apps have."), systemImage: "folder")
                Label(L("Dockiko works without internet and counts nothing. Only the daily update check asks GitHub for the newest version; you can turn it off in Settings."), systemImage: "wifi.slash")
            }
            .font(.system(size: 12)).foregroundColor(.quiet)
            HStack {
                Button(L("Report a problem…")) { NSWorkspace.shared.open(ProblemReport.url) }.explained(L("Opens a form on GitHub in your browser. Nothing is sent by itself."))
                Button(L("More apps…")) { NuvikoFamily.show(dutch: settings.isDutch) }.explained(L("The other apps of the Catelixs family."))
                CoffeeButton(dutch: settings.isDutch)
            }
        }
        MoreCards(id: .settings, text: L("Backups and the folder with your settings")) {
            BackupsCard()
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
                Button { addProfile() } label: { Label(L("Save this Dock as a profile…"), systemImage: "plus.rectangle.on.rectangle") }.explained(L("Keeps My Dock as it is now under a name, so you can switch back to it."))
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
                        .explained(on ? L("In use") : L("Use this profile"))
                    }
                }
                HStack {
                    Button(L("New profile…")) { addProfile() }.disabled(s.profiles.count >= Profiles.max).explained(L("Starts as a copy of this Dock. Then change it as you like."))
                    if let active = s.profiles.first(where: { $0.id == s.activeProfile }) {
                        Button(L("Rename…")) {
                            if let name = Profiles.askName(title: L("New name for this profile"), button: L("Rename"), name: active.name) {
                                settings.change { Profiles.rename(active.id, to: name, in: &$0) }
                            }
                        }
                        .explained(L("Another name for the profile in use."))
                        Button(L("Remove profile")) { settings.change { Profiles.remove(active.id, in: &$0) } }
                            .explained(L("Only the profile goes; My Dock stays as it is."))
                    }
                    Spacer()
                }
                Text(L("Also from the menu bar icon and the search bar: type the name of a profile.")).font(.caption).foregroundColor(.quiet)
                Divider()
                SwitchRow(L("Switch profiles by themselves"), help: L("Picks a profile by the app in front or the time, for example Work from 9 to 5. Nothing is kept or counted."),
                          settings.binding(\.autoProfiles))
                if s.autoProfiles {
                    ForEach(s.profiles) { profile in
                        HStack {
                            Text(profile.name).frame(minWidth: 90, alignment: .leading)
                            Text(ProfileRuleEditor.summary(profile.rule)).font(.system(size: 12)).foregroundColor(.quiet).lineLimit(1)
                            Spacer()
                            Button(L("Change…")) { editing = profile.id }.explained(L("Choose when this profile comes by itself."))
                                .popover(isPresented: Binding(get: { editing == profile.id }, set: { if !$0 { editing = nil } })) {
                                    ProfileRuleEditor(settings: settings, id: profile.id)
                                }
                        }
                    }
                    Picker(L("When nothing fits"), selection: settings.binding(\.otherwiseProfile)) {
                        Text(L("Stay with the profile in use")).tag(UUID?.none)
                        ForEach(s.profiles) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .frame(maxWidth: 420).explained(L("The profile for when no app or time of the others fits."))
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
                Image(systemName: "slider.horizontal.3").foregroundColor(.quiet)
                Text(L("You changed something. Apply it to the Dock of macOS?")).font(.callout)
                Spacer()
                if dock.isBusy { ProgressView().controlSize(.small) }
                Button(L("Undo my choices")) { dock.draft = dock.current }.disabled(dock.isBusy).explained(L("Forgets what you changed here. The Dock stays as it is."))
                Button(L("Apply")) { dock.apply() }.keyboardShortcut(.defaultAction).buttonStyle(.familyMain).disabled(dock.isBusy)
                    .explained(L("Changes the Dock of macOS now. “Back to my old Dock” always brings the old one back."))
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
                Text(L("No copy yet: the first one comes today.")).font(.system(size: 12)).foregroundColor(.quiet)
            }
            ForEach(copies, id: \.url) { copy in
                HStack {
                    Image(systemName: "clock.arrow.circlepath").foregroundColor(.quiet)
                    Text(copy.date.formatted(date: .complete, time: .shortened))
                    Spacer()
                    Button(L("Put back…")) { Backups.askRestore(copy.url, date: copy.date) }.explained(L("Goes back to the settings of that day. Dockiko asks first."))
                }
            }
            HStack {
                Button(L("Show backups folder")) {
                    try? FileManager.default.createDirectory(at: Backups.folder, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(Backups.folder)
                }
                .explained(L("Opens the folder with the copies in Finder."))
                Button(L("Show settings folder")) {
                    try? FileManager.default.createDirectory(at: AppInfo.home, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(AppInfo.home)
                }
                .explained(L("Opens the folder with everything Dockiko keeps on this Mac."))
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
            Text(L("When does “%@” come by itself?", name)).familyHeading(15)
            Text(L("While one of these apps is in front:")).font(.callout)
            if r.apps.isEmpty { Text(L("No apps yet.")).font(.caption).foregroundColor(.quiet) }
            ForEach(r.apps, id: \.self) { bundleID in
                HStack {
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) { AppIcon(path: url.path).frame(width: 20, height: 20) }
                    Text(Self.name(bundleID))
                    Spacer()
                    Button { change { $0.apps.removeAll { $0 == bundleID } } } label: { Image(systemName: "xmark.circle").foregroundColor(.quiet) }
                        .buttonStyle(.borderless).explained(L("This app no longer brings the profile.")).accessibilityLabel(L("Remove"))
                }
            }
            Menu(L("Add an app")) {
                let open = OpenApps.list.filter { $0.id != Bundle.main.bundleIdentifier }.compactMap(\.path)
                ForEach(Array(Set(open)).sorted(), id: \.self) { path in Button(Apps.name(of: path)) { add(URL(fileURLWithPath: path)) } }
                Divider()
                Button(L("Choose an app…")) { MyDockApps.chooseApps()?.forEach(add) }
            }
            .pillMenu()
            .disabled(r.apps.count >= ProfileRule.maxApps)
            .explained(L("The profile comes while this app is in front."))
            Divider()
            Toggle(L("Between two times"), isOn: Binding(get: { r.from != nil }, set: { on in change { $0.from = on ? 9 * 60 : nil; $0.to = on ? 17 * 60 : nil } }))
                .toggleStyle(.switch).explained(L("The profile comes at the first time and goes at the second."))
            if r.from != nil {
                HStack {
                    DatePicker(L("From"), selection: clock(\.from, 9 * 60), displayedComponents: .hourAndMinute)
                    DatePicker(L("to"), selection: clock(\.to, 17 * 60), displayedComponents: .hourAndMinute)
                }
                .fixedSize()
                Toggle(L("Only Monday to Friday"), isOn: Binding(get: { r.weekdaysOnly }, set: { on in change { $0.weekdaysOnly = on } }))
                    .explained(L("Not in the weekend."))
            }
            Text(L("An app wins over a time. Times that go past midnight work too.")).font(.caption).foregroundColor(.quiet)
        }
        .padding(18)
        .frame(width: 360)
    }
}
