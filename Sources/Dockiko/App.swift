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
        case .realDock: return L("Real Dock")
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

/// The parts of the pages My Dock and Real Dock, one at a time.
enum AppSection: String, Identifiable {
    case appearance, apps, behaviour, profiles
    case size, hiding, windows
    case whole
    var id: String { rawValue }

    var title: String {
        switch self {
        case .appearance: return L("Appearance")
        case .apps: return L("Apps")
        case .behaviour: return L("Behaviour")
        case .profiles: return L("Profiles")
        case .size: return L("Size and place")
        case .hiding: return L("Hiding")
        case .windows: return L("Apps and windows")
        case .whole: return ""
        }
    }

    /// The part a card is on.
    static func of(_ anchor: String?, on tab: AppTab) -> AppSection {
        switch (tab, anchor) {
        case (.myDock, "edit"): return .apps
        case (.myDock, "look"), (.myDock, "movement"), (.myDock, "hide"): return .behaviour
        case (.myDock, "profiles"): return .profiles
        case (.realDock, "hiding"): return .hiding
        case (.realDock, "windows"), (.realDock, "spaces"): return .windows
        default: return tab.sections.first ?? .whole
        }
    }
}

extension AppTab {
    var sections: [AppSection] {
        switch self {
        case .myDock: return [.appearance, .apps, .behaviour, .profiles]
        case .realDock: return [.size, .hiding, .windows]
        case .search, .settings: return []
        }
    }
}

/// Which page the window shows, and a short message at the top.
final class ViewState: ObservableObject {
    static let shared = ViewState()
    /// Another page starts with its first part.
    @Published var tab = AppTab.myDock { didSet { if tab != oldValue { section = tab.sections.first ?? .whole } } }
    @Published var section = AppSection.appearance
    @Published var message: String?
    /// A card to scroll to: from "Search the settings" (and screenshots in a debug build).
    @Published var scrollTo: String?
    /// "Tidy up my Dock" is open.
    #if DEBUG
    /// Screenshots of a test copy: `--tidy` opens it.
    @Published var showsTidy = CommandLine.arguments.contains("--tidy")
    #else
    @Published var showsTidy = false
    #endif

    /// Goes to a page and a card on it. Again the same card scrolls again.
    func show(_ tab: AppTab, at anchor: String?) {
        self.tab = tab
        scrollTo = nil
        if anchor != nil { section = .of(anchor, on: tab) }
        guard let anchor else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.scrollTo = anchor }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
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
        if settings.isFirstStart { settings.change { DockLook.start(&$0.myDock, like: RealDock.shared.current) } }
        MyDock.shared.start()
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
            AppSettings.shared.change { $0.uiTheme = theme; $0.uiEffect = .theme }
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
        if let index = CommandLine.arguments.firstIndex(of: "--scroll"), index + 1 < CommandLine.arguments.count {
            let target = CommandLine.arguments[index + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { ViewState.shared.scrollTo = target }
        }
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
        if CommandLine.arguments.contains("--smooth-test") { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { SmoothTest.run() } }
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
            let new = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 920, height: 680), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                               backing: .buffered, defer: false)
            new.title = "Dockiko"
            new.titlebarAppearsTransparent = true
            new.titleVisibility = .hidden
            new.minSize = NSSize(width: 760, height: 560)
            new.isReleasedWhenClosed = false
            new.delegate = self
            new.appearance = settings.values.uiAppearance.appearance
            new.contentView = PlainHosting(rootView: MainView(settings: settings, state: ViewState.shared))
            new.setFrameAutosaveName("Dockiko")
            if !new.setFrameUsingName("Dockiko") { new.center() }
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
        edit.addItem(NSMenuItem(title: L("Undo"), action: Selector(("undo:")), keyEquivalent: "z"))
        edit.addItem(NSMenuItem(title: L("Redo"), action: Selector(("redo:")), keyEquivalent: "Z"))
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
        add(menu, L("Settings of the real Dock…"), #selector(openRealDock))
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
