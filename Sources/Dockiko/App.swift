import AppKit
import Combine
import SwiftUI

@main
enum Main {
    static func main() {
        #if DEBUG
        if CommandLine.arguments.contains("--self-test") {
            exit(SelfTest.run() ? 0 : 1)
        }
        #endif
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case myDock, realDock, search, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .realDock: return L("Dock of macOS")
        case .myDock: return L("My Dock")
        case .search: return L("Search bar")
        case .settings: return L("Settings")
        }
    }
    var symbol: String {
        switch self {
        case .realDock: return "slider.horizontal.3"
        case .myDock: return "dock.rectangle"
        case .search: return "text.magnifyingglass"
        case .settings: return "gearshape"
        }
    }
}

extension AppTab {
    /// What you find there.
    var text: String {
        switch self {
        case .myDock: return L("A Dock of your own: its look, its apps and its place.")
        case .realDock: return L("The settings of the Dock every Mac has. You can always go back to your old Dock.")
        case .search: return L("Find apps and files from anywhere with one shortcut.")
        case .settings: return L("Language, starting up, updates and how this window looks.")
        }
    }
}

/// The parts of the pages My Dock and Dock of macOS, one at a time. My Dock is sorted by what you see.
enum AppSection: String, Identifiable {
    case style, bar, icons, movement, apps, place
    case size, hiding, windows
    case whole
    var id: String { rawValue }

    var title: String {
        switch self {
        case .style: return L("Style")
        case .bar: return L("Bar")
        case .icons: return L("Icons")
        case .movement: return L("Movement")
        case .apps: return L("Apps")
        case .place: return L("Place")
        case .size: return L("Size and place")
        case .hiding: return L("Hiding")
        case .windows: return L("Apps and windows")
        case .whole: return ""
        }
    }

    /// What you change there.
    var text: String {
        switch self {
        case .style: return L("A whole new look with one click.")
        case .bar: return L("The bar behind the icons: theme, colours and corners.")
        case .icons: return L("How big the icons are, their names, and the mark under open apps.")
        case .movement: return L("What icons do under the mouse and when an app opens.")
        case .apps: return L("Which apps and folders are in My Dock, and in which order.")
        case .place: return L("Which side of the screen, hiding, and the shortcut.")
        case .size: return L("How big the Dock of macOS is, and at which side.")
        case .hiding: return L("Whether the Dock of macOS goes away by itself, and how fast.")
        case .windows: return L("Recent apps, small windows and empty spaces.")
        case .whole: return ""
        }
    }
}

extension AppTab {
    var sections: [AppSection] {
        switch self {
        case .myDock: return [.style, .bar, .icons, .movement, .apps, .place]
        case .realDock: return [.size, .hiding, .windows]
        case .search, .settings: return []
        }
    }
}

/// What you rarely need waits behind "More", one per page.
enum AppMore: String { case bar, movement, windows, settings }

/// Which page the window shows, and a short message at the top.
final class ViewState: ObservableObject {
    static let shared = ViewState()
    /// Another page starts with its first part.
    @Published var tab = AppTab.myDock { didSet { if tab != oldValue { section = tab.sections.first ?? .whole } } }
    @Published var section = AppSection.style
    @Published var message: String?
    /// A card to scroll to: from "Search the settings" (and screenshots in a debug build).
    @Published var scrollTo: String?
    /// The pages where "More" is open; it stays open until Dockiko quits.
    @Published var openMore: Set<AppMore> = []
    /// The pop-up with profiles is open.
    @Published var showsProfiles = false
    /// "Tidy up my Dock" is open.
    #if DEBUG
    /// Screenshots of a test copy: `--tidy` opens it.
    @Published var showsTidy = CommandLine.arguments.contains("--tidy")
    #else
    @Published var showsTidy = false
    #endif

    /// Goes to a page, and a part of it.
    func show(_ tab: AppTab, _ section: AppSection? = nil) {
        // Who goes somewhere else is done with the welcome; it would also hide a setting that was searched for.
        if tab != .myDock || section != nil { AppSettings.shared.endWelcome() }
        self.tab = tab
        if let section, tab.sections.contains(section) { self.section = section }
        scrollTo = nil
    }

    /// Goes to one setting, which lights up for a moment. The same one again works again.
    func show(_ place: SettingsPlace) {
        show(place.tab, place.section)
        Found.shared.titles = []
        if let more = place.more { openMore.insert(more) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            if place.id == "profiles" { self.showsProfiles = true; return }
            self.scrollTo = Found.shared.light(place.title, else: place.near)
        }
    }

    /// One step back, or forward again, in what you changed.
    func undo() { AppSettings.shared.undo() }
    func redo() { AppSettings.shared.redo() }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate, NSMenuItemValidation {
    static weak var shared: AppDelegate?
    private var statusItem: NSStatusItem?
    private var window: NSWindow?
    private var subscriptions = Set<AnyCancellable>()
    private let settings = AppSettings.shared

    private var backupTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.shared = self
        // Two copies would each put a Dock on the screen.
        if let id = Bundle.main.bundleIdentifier, !AppInfo.isTest,
           let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != .current }) {
            other.activate(options: [])
            NSApp.terminate(nil)
            return
        }
        makeMainMenu()
        showStatusItem(settings.values.showsMenuIcon)
        if settings.lostProfiles { ViewState.shared.message = L("Some profiles could not be read and were left out. A copy of your settings file was kept.") }
        if settings.isDamaged { ViewState.shared.message = L("Your settings could not be read. A copy of the file was kept, and Dockiko started fresh.") }
        if AppInfo.isRunningFromDownload { ViewState.shared.message = L("Tip: drag Dockiko to Applications, so it can open at login and update itself.") }

        // Someone new starts with a Dock like the one of macOS. Who already uses Dockiko keeps the look they have.
        if settings.isFirstStart { settings.changeQuietly { DockLook.start(&$0.myDock, like: RealDock.shared.current) } }
        // The welcome is for the first time only, not for who already has a My Dock and never pressed Done.
        else if settings.values.myDock.isFilled { settings.endWelcome() }
        MyDock.shared.start()
        GroupIcons.shared.start()
        Search.shared.start()
        // Profiles that switch by themselves: never in a test copy, where it could follow the apps of the person testing.
        if !AppInfo.isTest {
            AutoProfiles.shared.start()
            settings.$values.map { [$0.autoProfiles ? 1 : 0] + $0.profiles.map(\.rule.hashValue) + [$0.otherwiseProfile?.hashValue ?? 0] }
                .removeDuplicates().dropFirst().receive(on: DispatchQueue.main).sink { _ in AutoProfiles.shared.reset() }.store(in: &subscriptions)
        }
        // A copy of the settings each day; a Mac that stays on gets one every new day too.
        Backups.makeIfNeeded(from: settings.file)
        backupTimer = Timer.scheduledTimer(withTimeInterval: 3 * 3600, repeats: true) { _ in Backups.makeIfNeeded(from: AppSettings.shared.file) }
        backupTimer?.tolerance = 600
        // Nuviko can see Dockiko and give it the same style as the other apps.
        NuvikoLink.start(isOn: !AppInfo.isTest, theme: { AppSettings.shared.values.uiTheme.rawValue }) { name in
            guard let theme = UITheme(rawValue: name) else { return false }
            AppSettings.shared.changeQuietly { $0.uiTheme = theme; $0.uiEffect = .theme }
            return true
        }
        // Once, at the third start: the other apps of the family, and Nuviko that installs them.
        NuvikoFamily.start(isOn: !AppInfo.isTest, dutch: { AppSettings.shared.isDutch })

        settings.$values.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] new in
            self?.window?.appearance = new.uiAppearance.appearance
            self?.showStatusItem(new.showsMenuIcon)
        }.store(in: &subscriptions)
        settings.$values.map(\.language).removeDuplicates().dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in
            self?.makeMainMenu()
            MyDock.shared.rebuild()
        }.store(in: &subscriptions)

        // Not when the Mac starts it at login, or Nuviko after an update.
        let isLogin = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
        // Opened by a person: the window. Without an icon in the menu bar that is the only way in, but at login or after
        // an update (Nuviko) it starts quietly, as the other apps of the family do.
        let quiet = CommandLine.arguments.contains("--background") || isLogin
        if !quiet || settings.isFirstStart && !CommandLine.arguments.contains("--background") {
            openWindow()
        }
        #if DEBUG
        // For screenshots and tests: open on one page, or with the search bar. Not in a release.
        if let index = CommandLine.arguments.firstIndex(of: "--tab"), index + 1 < CommandLine.arguments.count, let tab = AppTab(rawValue: CommandLine.arguments[index + 1]) {
            openWindow(tab: tab)
        }
        if let index = CommandLine.arguments.firstIndex(of: "--section"), index + 1 < CommandLine.arguments.count, let section = AppSection(rawValue: CommandLine.arguments[index + 1]) {
            ViewState.shared.section = section
        }
        if let index = CommandLine.arguments.firstIndex(of: "--search") {
            let text = index + 1 < CommandLine.arguments.count ? CommandLine.arguments[index + 1] : ""
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                Search.shared.show()
                if !text.hasPrefix("--") { Search.shared.query = text }
            }
        }
        if let index = CommandLine.arguments.firstIndex(of: "--play"), index + 1 < CommandLine.arguments.count,
           let effect = OpenEffect(rawValue: CommandLine.arguments[index + 1]) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                if let first = MyDock.shared.tiles.first(where: { $0.path != nil }) { MyDock.shared.play(effect, on: first.id) }
            }
        }
        if CommandLine.arguments.contains("--save-settings") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { AppSettings.shared.saveNow() } }
        if CommandLine.arguments.contains("--reveal") { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { MyDock.shared.setTucked(false) } }
        if let index = CommandLine.arguments.firstIndex(of: "--find"), index + 1 < CommandLine.arguments.count {
            let word = CommandLine.arguments[index + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if let place = SettingsPlace.find(word).first { ViewState.shared.show(place) } }
        }
        if let index = CommandLine.arguments.firstIndex(of: "--try"), index + 1 < CommandLine.arguments.count, let effect = HoverEffect(rawValue: CommandLine.arguments[index + 1]) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { Trying.shared.enter(.init(id: "mouse \(effect.rawValue)", text: L("This is “%@”. Click to choose it.", effect.title), show: .mouse) { $0.underMouse = effect }) }
        }
        if let index = CommandLine.arguments.firstIndex(of: "--scroll"), index + 1 < CommandLine.arguments.count {
            let target = CommandLine.arguments[index + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { ViewState.shared.scrollTo = target }
        }
        if CommandLine.arguments.contains("--more") { ViewState.shared.openMore = [.bar, .movement, .windows, .settings] }
        if CommandLine.arguments.contains("--draft") { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { RealDock.shared.draft.size += 4 } }
        // Pictures for the GitHub page: the mouse "over" one icon, so the effect under the mouse shows.
        if let index = CommandLine.arguments.firstIndex(of: "--hover"), index + 1 < CommandLine.arguments.count, let n = Int(CommandLine.arguments[index + 1]) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                let tiles = MyDock.shared.tiles
                guard tiles.indices.contains(n), let screen = MyDock.shared.screensInUse.first else { return }
                MyDock.shared.pinsHover = true
                MyDock.shared.hoverScreen = MyDock.panelKey(screen, index: 0)
                MyDock.shared.hovered = tiles[n].id
            }
        }
        // `--picture file.png [width height]`: the window draws itself in a file and the test copy stops. Also works with the screen locked.
        if let index = CommandLine.arguments.firstIndex(of: "--picture"), index + 1 < CommandLine.arguments.count, AppInfo.isTest {
            let rest = CommandLine.arguments.dropFirst(index + 1).map { $0 }
            if rest.count > 2, let w = Double(rest[1]), let h = Double(rest[2]) { window?.setContentSize(NSSize(width: w, height: h)) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                guard let view = self?.window?.contentView, let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { exit(1) }
                if let context = NSGraphicsContext(bitmapImageRep: picture), let back = self?.window?.backgroundColor {
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current = context
                    view.effectiveAppearance.performAsCurrentDrawingAppearance { back.setFill(); view.bounds.fill() }
                    NSGraphicsContext.restoreGraphicsState()
                }
                view.cacheDisplay(in: view.bounds, to: picture)
                try? picture.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: rest[0]))
                exit(0)
            }
        }
        if CommandLine.arguments.contains("--smooth-test") { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { SmoothTest.run() } }
        if CommandLine.arguments.contains("--find-test") { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { StressTest.findEverything() } }
        // From a timer: the test waits, and the main queue has to go on meanwhile.
        if CommandLine.arguments.contains("--carry-test") { Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in StressTest.carry() } }
        if CommandLine.arguments.contains("--mouse-test") { Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in StressTest.mouse() } }
        if CommandLine.arguments.contains("--stress-test") { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { StressTest.run() } }
        #endif
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { Updates.shared.checkDaily() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openWindow()
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        // Something else may have changed the Dock meanwhile.
        RealDock.shared.reload()
    }

    func applicationWillTerminate(_ notification: Notification) {
        MyDock.shared.quitting()
        settings.saveNow()
    }

    // MARK: Window

    @objc func openWindowFromMenu() { openWindow(tab: nil) }
    func openWindow() { openWindow(tab: nil) }

    func openWindow(tab: AppTab?) {
        if let tab { ViewState.shared.tab = tab }
        if window == nil {
            let new = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                               backing: .buffered, defer: false)
            new.title = "Dockiko"
            new.titlebarAppearsTransparent = true
            new.titleVisibility = .hidden
            new.minSize = NSSize(width: 860, height: 560)
            new.isReleasedWhenClosed = false
            new.delegate = self
            new.appearance = settings.values.uiAppearance.appearance
            new.contentView = PlainHosting(rootView: MainView(settings: settings, state: ViewState.shared))
            new.setFrameAutosaveName("Dockiko")
            if !new.setFrameUsingName("Dockiko") { new.center() }
            // A window kept from before the pages were at the left can be too small for them.
            let small = new.frame.size, least = new.minSize
            if small.width < least.width || small.height < least.height {
                new.setFrame(NSRect(x: new.frame.minX, y: new.frame.maxY - max(small.height, least.height), width: max(small.width, least.width), height: max(small.height, least.height)), display: false)
            }
            window = new
        }
        // A test copy is a bare program without an icon: in the real Dock it would show as a nameless "exec" tile,
        // one for every test run. It shows its window without ever going into the Dock.
        // Also a bare program started without DOCKIKO_HOME (not inside Dockiko.app) stays out of the Dock.
        if !AppInfo.isTest, Bundle.main.bundlePath.hasSuffix(".app") { NSApp.setActivationPolicy(.regular) }
        // A test copy never takes the keyboard from what someone is typing in.
        if AppInfo.isTest { window?.orderFrontRegardless(); return }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        guard (notification.object as? NSWindow) === window else { return }
        settings.endWelcome()
        // Without the window there is nothing to keep in memory.
        window?.contentView = nil
        window = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            // Not at once: opened again right away, the Dock would keep an extra icon.
            if self?.window == nil { NSApp.setActivationPolicy(.accessory) }
        }
    }

    // MARK: Menus

    private func makeMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: L("About Dockiko"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: ""))
        appMenu.addItem(.separator())
        add(appMenu, L("Settings…"), #selector(openSettings), ",")
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: L("Hide Dockiko"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        appMenu.addItem(NSMenuItem(title: L("Quit Dockiko"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        // Without an Edit menu, copy and paste would not work in text fields.
        let editItem = NSMenuItem()
        let edit = NSMenu(title: L("Edit"))
        edit.addItem(NSMenuItem(title: L("Undo"), action: #selector(undoStep), keyEquivalent: "z"))
        edit.addItem(NSMenuItem(title: L("Redo"), action: #selector(redoStep), keyEquivalent: "Z"))
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: L("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: L("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: L("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: L("Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: L("Window"))
        windowMenu.addItem(NSMenuItem(title: L("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowMenu.addItem(NSMenuItem(title: L("Minimise"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        windowItem.submenu = windowMenu
        main.addItem(windowItem)
        NSApp.mainMenu = main
    }

    // MARK: Undo

    /// While someone types, ⌘Z belongs to the text.
    private var typing: UndoManager? {
        guard let text = NSApp.keyWindow?.firstResponder as? NSTextView, let manager = text.undoManager, manager.canUndo || manager.canRedo else { return nil }
        return manager
    }
    /// Only where you see what comes back: not in the search bar, a sheet, the welcome, or on the page of the Dock of macOS, which has its own way back.
    private var undoesSettings: Bool { window != nil && NSApp.keyWindow === window && ViewState.shared.tab != .realDock && settings.values.knowsBasics }

    @objc private func undoStep() {
        if let typing { typing.undo() } else if undoesSettings { ViewState.shared.undo() }
    }
    @objc private func redoStep() {
        if let typing { typing.redo() } else if undoesSettings { ViewState.shared.redo() }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(undoStep): return typing?.canUndo ?? (undoesSettings && settings.canUndo)
        case #selector(redoStep): return typing?.canRedo ?? (undoesSettings && settings.canRedo)
        default: return true
        }
    }

    @objc private func openSettings() { openWindow(tab: .settings) }

    private func showStatusItem(_ shows: Bool) {
        if !shows {
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "dock.rectangle", accessibilityDescription: AppInfo.name)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    /// Built again every time it opens, so it is always up to date.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem?.menu else { return }
        menu.removeAllItems()
        add(menu, L("Open Dockiko…"), #selector(openWindowFromMenu))
        let s = settings.values
        if s.search.isOn { add(menu, L("Search…") + "   " + s.search.hotKey.title, #selector(openSearch)) }
        menu.addItem(.separator())
        add(menu, L("My Dock"), #selector(toggleMyDock)).state = s.myDock.isOn ? .on : .off
        for profile in s.profiles {
            let item = add(menu, "   " + profile.name, #selector(useProfile(_:)))
            item.representedObject = profile.id
            item.state = profile.id == s.activeProfile ? .on : .off
        }
        add(menu, L("Settings of the Dock of macOS…"), #selector(openRealDock))
        if RealDock.shared.backupDate != nil { add(menu, L("Back to my old Dock…"), #selector(askRestore)) }
        if let release = Updates.shared.available { add(menu, L("Version %@ is available", release.version) + "…", #selector(openSettings)) }
        menu.addItem(.separator())
        add(menu, L("Open at login"), #selector(toggleLogin)).state = LoginItem.isOn ? .on : .off
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L("Quit Dockiko"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @discardableResult private func add(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func openSearch() { Search.shared.show() }
    @objc private func useProfile(_ item: NSMenuItem) {
        guard let id = item.representedObject as? UUID else { return }
        settings.change { Profiles.use(id, in: &$0) }
    }
    @objc private func openRealDock() { openWindow(tab: .realDock) }

    @objc private func toggleMyDock() {
        if settings.values.myDock.isOn { settings.change { $0.myDock.isOn = false } } else { MyDock.shared.turnOn() }
    }

    @objc private func toggleLogin() {
        if let problem = LoginItem.set(!LoginItem.isOn) {
            ViewState.shared.message = problem
            openWindow()
        }
    }

    @objc func askRestore() {
        NSApp.activate(ignoringOtherApps: true)
        if Self.confirmRestore() { Self.restoreOldDock() }
    }

    /// Back to the old Dock, and My Dock stops hiding it: otherwise My Dock would hide it again a moment later.
    static func restoreOldDock() {
        let settings = AppSettings.shared
        if settings.values.myDock.hidesRealDock || settings.values.myDock.realHidingBefore != nil {
            settings.change { $0.myDock.hidesRealDock = false; $0.myDock.realHidingBefore = nil }
        }
        RealDock.shared.restoreOriginal()
    }

    /// Always asked first: the Dock restarts, and the settings of before Dockiko come back.
    static func confirmRestore() -> Bool {
        let alert = NSAlert()
        alert.messageText = L("Back to your old Dock?")
        alert.informativeText = L("The size, place, hiding and other settings go back to how they were before Dockiko changed them. Spaces Dockiko added go away. Your apps in the Dock stay where they are.")
        alert.addButton(withTitle: L("Back to my old Dock"))
        alert.addButton(withTitle: L("Cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }
}
