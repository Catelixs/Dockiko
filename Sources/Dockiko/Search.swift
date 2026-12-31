import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

// The search bar: apps, files and folders on this Mac, a small calculator, and quick actions for the family.
// Everything stays on the Mac: files are found with macOS's own index, nothing goes online.

enum HotKeyChoice: String, Codable, CaseIterable, Identifiable {
    case optionSpace, controlOptionSpace, shiftCommandSpace, commandSpace
    var id: String { rawValue }
    var title: String {
        switch self {
        case .optionSpace: return "⌥ Space".replacingOccurrences(of: "Space", with: L("Space bar"))
        case .controlOptionSpace: return "⌃⌥ Space".replacingOccurrences(of: "Space", with: L("Space bar"))
        case .shiftCommandSpace: return "⇧⌘ Space".replacingOccurrences(of: "Space", with: L("Space bar"))
        case .commandSpace: return "⌘ Space".replacingOccurrences(of: "Space", with: L("Space bar"))
        }
    }
    var modifiers: UInt32 {
        switch self {
        case .optionSpace: return UInt32(optionKey)
        case .controlOptionSpace: return UInt32(controlKey | optionKey)
        case .shiftCommandSpace: return UInt32(shiftKey | cmdKey)
        case .commandSpace: return UInt32(cmdKey)
        }
    }
}

struct SearchSettings: Codable, Equatable {
    var isOn = true
    var hotKey = HotKeyChoice.optionSpace
    var searchesFiles = true
    /// Apps you opened from the search bar, newest first: they come first next time. Only on this Mac.
    var recent: [String] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SearchSettings()
        isOn = c.value(.isOn, d.isOn)
        hotKey = c.value(.hotKey, d.hotKey)
        searchesFiles = c.value(.searchesFiles, d.searchesFiles)
        recent = Array(c.value(.recent, d.recent).prefix(20))
    }
}

/// A shortcut that shows and hides My Dock. Off at the start: Dockiko never takes a key you did not choose.
enum MyDockKey: String, Codable, CaseIterable, Identifiable {
    case off, controlOptionD, controlOptionM, controlOptionCommandD
    var id: String { rawValue }
    var title: String {
        switch self {
        case .off: return L("Off")
        case .controlOptionD: return "⌃⌥D"
        case .controlOptionM: return "⌃⌥M"
        case .controlOptionCommandD: return "⌃⌥⌘D"
        }
    }
    /// The key and the modifiers; nil when off.
    var key: (code: UInt32, modifiers: UInt32)? {
        switch self {
        case .off: return nil
        case .controlOptionD: return (UInt32(kVK_ANSI_D), UInt32(controlKey | optionKey))
        case .controlOptionM: return (UInt32(kVK_ANSI_M), UInt32(controlKey | optionKey))
        case .controlOptionCommandD: return (UInt32(kVK_ANSI_D), UInt32(controlKey | optionKey | cmdKey))
        }
    }
}

/// A shortcut for the whole Mac, through the Carbon function that needs no extra permission.
/// `shared` opens the search bar; `myDock` shows and hides My Dock.
final class HotKey {
    static let shared = HotKey(id: 1)
    static let myDock = HotKey(id: 2)
    var action: () -> Void = {}
    private let id: UInt32
    private var ref: EventHotKeyRef?
    private static var handler: EventHandlerRef?
    private static var all: [UInt32: HotKey] = [:]
    /// The shortcut could not be registered: another app has it.
    private(set) var isTaken = false

    private init(id: UInt32) { self.id = id }

    @discardableResult func register(_ choice: HotKeyChoice?) -> Bool {
        register(choice.map { (UInt32(kVK_Space), $0.modifiers) })
    }

    @discardableResult func register(_ key: (code: UInt32, modifiers: UInt32)?) -> Bool {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        isTaken = false
        Self.all[id] = self
        guard let key else { return true }
        if Self.handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var pressed = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                  MemoryLayout<EventHotKeyID>.size, nil, &pressed)
                let which = pressed.id
                DispatchQueue.main.async { HotKey.all[which]?.action() }
                return noErr
            }, 1, &spec, nil, &Self.handler)
        }
        let hotKeyID = EventHotKeyID(signature: OSType(0x444B_4B4F), id: id)
        let status = RegisterEventHotKey(key.code, key.modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        isTaken = status != noErr
        return !isTaken
    }
}

// MARK: - Calculator

/// A small calculator: + − × ÷, ^, %, brackets, and a comma or a dot for decimals. It never runs code.
enum Calculator {
    static func looksLikeSum(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard t.count >= 2, t.count <= 200, t.contains(where: \.isNumber) else { return false }
        return t.contains(where: { "+-*/×÷x^%()".contains($0) }) && t.allSatisfy { "0123456789.,+-*/×÷x^%() ".contains($0) }
    }

    static func evaluate(_ text: String) -> Double? {
        guard looksLikeSum(text) else { return nil }
        var parser = Parser(Array(text.replacingOccurrences(of: " ", with: "")))
        guard let value = parser.expression(), parser.index == parser.chars.count, value.isFinite else { return nil }
        // "5-" or "(3)" alone is no sum worth showing.
        return value
    }

    static func format(_ value: Double, dutch: Bool) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 10
        f.usesGroupingSeparator = true
        f.locale = Locale(identifier: dutch ? "nl_NL" : "en_US")
        if abs(value) >= 1e15 || (abs(value) < 1e-9 && value != 0) {
            f.numberStyle = .scientific
            f.maximumFractionDigits = 6
        }
        return f.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    private struct Parser {
        let chars: [Character]
        var index = 0
        var depth = 0
        init(_ chars: [Character]) { self.chars = chars }

        private var next: Character? { index < chars.count ? chars[index] : nil }

        mutating func expression() -> Double? {
            depth += 1
            defer { depth -= 1 }
            guard depth < 40, var value = term() else { return nil }
            while let c = next, c == "+" || c == "-" {
                index += 1
                guard let right = term() else { return nil }
                value = c == "+" ? value + right : value - right
            }
            return value
        }

        mutating func term() -> Double? {
            guard var value = power() else { return nil }
            while let c = next, "*/×÷x".contains(c) {
                index += 1
                guard let right = power() else { return nil }
                if c == "/" || c == "÷" {
                    guard right != 0 else { return nil }
                    value /= right
                } else { value *= right }
            }
            return value
        }

        mutating func power() -> Double? {
            guard let base = unary() else { return nil }
            if next == "^" {
                index += 1
                depth += 1
                defer { depth -= 1 }
                guard depth < 40, let exponent = power() else { return nil }
                return pow(base, exponent)
            }
            return base
        }

        mutating func unary() -> Double? {
            if next == "-" || next == "+" {
                let minus = next == "-"
                index += 1
                depth += 1
                defer { depth -= 1 }
                guard depth < 40, let value = unary() else { return nil }
                return minus ? -value : value
            }
            guard var value = primary() else { return nil }
            while next == "%" { index += 1; value /= 100 }
            return value
        }

        mutating func primary() -> Double? {
            if next == "(" {
                index += 1
                guard let value = expression(), next == ")" else { return nil }
                index += 1
                return value
            }
            var digits = ""
            while let c = next, c.isNumber || c == "." || c == "," {
                digits.append(c == "," ? "." : c)
                index += 1
            }
            guard !digits.isEmpty, digits.filter({ $0 == "." }).count <= 1 else { return nil }
            return Double(digits)
        }
    }
}

// MARK: - What can be found

enum ResultKind: Int, Comparable {
    case sum, action, app, folder, file
    static func < (a: ResultKind, b: ResultKind) -> Bool { a.rawValue < b.rawValue }
    var title: String {
        switch self {
        case .sum: return L("Calculation")
        case .action: return L("Quick actions")
        case .app: return L("Apps")
        case .folder: return L("Folders")
        case .file: return L("Files")
        }
    }
}

enum QuickAction: String {
    case toggleMyDock, openSettings, openRealDock, openApp, useProfile, tidyMyDock
}

struct SearchResult: Identifiable, Equatable {
    var id: String
    var kind: ResultKind
    var title: String
    var subtitle = ""
    var path: String?
    var symbol: String?
    var action: QuickAction?
    var score = 0
}

/// The apps on this Mac, read once and again when the search bar opens after a while.
enum AppIndex {
    struct App { let name, path, lower, initials: String }
    private(set) static var apps: [App] = []
    private static var readAt = Date.distantPast
    private static var isReading = false

    /// `done` runs on the main thread when a new list came in, so what is shown can use it.
    static func refreshIfOld(done: (() -> Void)? = nil) {
        guard Date().timeIntervalSince(readAt) > 300, !isReading else { return }
        isReading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let found = read()
            DispatchQueue.main.async { apps = found; readAt = Date(); isReading = false; done?() }
        }
    }

    static func read() -> [App] {
        let files = FileManager.default
        let places = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                      files.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path]
        var seen = Set<String>(), list: [App] = []
        func add(_ path: String) {
            let path = (path as NSString).standardizingPath
            guard path.hasSuffix(".app"), seen.insert(path).inserted else { return }
            let name = Apps.name(of: path)
            let initials = String(name.split(whereSeparator: { $0 == " " || $0 == "-" }).compactMap(\.first)).lowercased()
            list.append(App(name: name, path: path, lower: name.lowercased(), initials: initials))
        }
        for place in places {
            for item in (try? files.contentsOfDirectory(atPath: place)) ?? [] {
                let path = (place as NSString).appendingPathComponent(item)
                if item.hasSuffix(".app") { add(path) }
                // One folder deeper, for apps that come in a folder of their own.
                else if place == "/Applications", !item.hasPrefix("."), item != "Utilities" {
                    for inner in ((try? files.contentsOfDirectory(atPath: path)) ?? []).prefix(40) where inner.hasSuffix(".app") {
                        add((path as NSString).appendingPathComponent(inner))
                    }
                }
            }
        }
        add("/System/Library/CoreServices/Finder.app")
        return list
    }

    /// Higher is better; 0 is no match.
    static func score(_ app: App, lowered q: String) -> Int {
        if app.lower == q { return 1000 }
        if app.lower.hasPrefix(q) { return 900 - min(app.lower.count, 100) }
        if app.lower.split(separator: " ").contains(where: { $0.hasPrefix(q) }) { return 700 - min(app.lower.count, 100) }
        if q.count >= 2, app.initials.hasPrefix(q) { return 600 }
        if q.count >= 2, app.lower.contains(q) { return 400 - min(app.lower.count, 100) }
        return 0
    }
}

/// The other apps of the family, for quick actions.
enum Family {
    struct Member { let name, bundleID, symbol: String; let words: [String] }
    static let members = [
        Member(name: "Nuviko", bundleID: "io.github.catelixs.nuviko", symbol: "square.stack.3d.up.fill", words: ["update", "install", "bijwerken", "installeren", "family", "familie"]),
        Member(name: "Velieko", bundleID: "io.github.catelixs.velieko", symbol: "photo.on.rectangle.angled", words: ["wallpaper", "background", "achtergrond", "video"]),
        Member(name: "Curviko", bundleID: "io.github.catelixs.curviko", symbol: "cursorarrow.motionlines", words: ["cursor", "mouse", "muis", "pointer"]),
        Member(name: "Widiko", bundleID: "io.github.catelixs.widiko", symbol: "square.grid.2x2", words: ["widget", "widgets", "clock", "klok", "weather", "weer"]),
        Member(name: "Ikooniko", bundleID: "io.github.catelixs.ikooniko", symbol: "folder.fill", words: ["icon", "icons", "icoon", "iconen", "folder", "map"]),
    ]

    static func path(_ member: Member) -> String? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: member.bundleID)?.path }
}

// MARK: - The search itself

final class Search: ObservableObject {
    static let shared = Search()

    @Published var query = "" { didSet { if query != oldValue { changed() } } }
    @Published private(set) var results: [SearchResult] = []
    @Published var selected = 0
    @Published private(set) var isVisible = false
    @Published private(set) var appearing = false
    /// True while the index of macOS still looks for files, so "nothing found" waits until it is sure.
    @Published private(set) var isLooking = false
    /// The mouse only chooses a result after it really moved: a list that appears under a resting mouse must not
    /// move the choice away from the best result (Return would then open something else).
    private(set) var mouseMoved = false
    private var moves: Any?
    private var panel: SearchPanel?
    private var fileQuery: NSMetadataQuery?
    private var fileResults: [SearchResult] = []
    private var fileObserver: NSObjectProtocol?
    private var pending: DispatchWorkItem?
    private var keys: Any?
    private var subscriptions = Set<AnyCancellable>()
    private let settings = AppSettings.shared

    func start() {
        HotKey.shared.action = { [weak self] in self?.toggle() }
        settings.$values.map(\.search).map { $0.isOn ? $0.hotKey : nil }.removeDuplicates().receive(on: DispatchQueue.main).sink { choice in
            if !AppInfo.isTest { HotKey.shared.register(choice) }
        }.store(in: &subscriptions)
        AppIndex.refreshIfOld { [weak self] in self?.appsRead() }
    }

    private func appsRead() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if isVisible, !text.isEmpty { combine(text) }
    }

    func toggle() { isVisible ? hide() : show() }

    func show() {
        // Already open (from the menu, say): only bring it forward, or the keys would be caught twice.
        if isVisible, let panel { if !AppInfo.isTest { panel.makeKeyAndOrderFront(nil) }; return }
        // Typed before the apps were read: look again with the new list, or it says "Nothing found".
        AppIndex.refreshIfOld { [weak self] in self?.appsRead() }
        // Fresh icons each time the bar opens, so an app that was updated meanwhile shows its new icon.
        SearchIcons.forget()
        Apps.forgetChangedIcons()
        if panel == nil {
            let panel = SearchPanel()
            panel.contentView = NSHostingView(rootView: SearchView(search: self, settings: settings))
            panel.onLoseFocus = { [weak self] in self?.hide() }
            self.panel = panel
        }
        guard let panel else { return }
        place(panel)
        query = ""
        results = baseResults()
        selected = 0
        mouseMoved = false
        isVisible = true
        appearing = false
        // A test copy never takes the keyboard from what someone is typing in.
        if AppInfo.isTest { panel.orderFrontRegardless() } else { panel.makeKeyAndOrderFront(nil) }
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82)) { appearing = true }
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.panel else { return event }
            return self.handle(event) ? nil : event
        }
        moves = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            if event.window === self?.panel { self?.mouseMoved = true }
            return event
        }
    }

    func hide() {
        guard isVisible else { return }
        isVisible = false
        appearing = false
        // Closed right after typing: the files would still be looked for.
        pending?.cancel()
        fileQuery?.stop()
        fileQuery = nil
        isLooking = false
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
        if let moves { NSEvent.removeMonitor(moves) }
        moves = nil
        panel?.orderOut(nil)
    }

    /// Low on the screen where the mouse is, just above My Dock: as if it comes up out of the Dock.
    private func place(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        // No screen at all (a lid closed, a screen being changed): stay where it is, never crash.
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame, my = settings.values.myDock
        let above = my.isOn && my.edge == .bottom && !my.autoHides ? DockRuler(my, size: MyDock.shared.size).thickness + 14 : 40
        let width = min(660.0, visible.width - 40), height = min(520.0, visible.height - above - 20)
        panel.setFrame(NSRect(x: visible.midX - width / 2, y: visible.minY + above, width: width, height: height).integral, display: true)
    }

    /// Arrows choose, Return opens, ⌘Return shows it in the Finder, Escape closes.
    private func handle(_ event: NSEvent) -> Bool {
        switch Int(event.keyCode) {
        case kVK_Escape:
            if query.isEmpty { hide() } else { query = "" }
            return true
        case kVK_DownArrow:
            if !results.isEmpty { selected = min(selected + 1, results.count - 1) }
            return true
        case kVK_UpArrow:
            selected = max(selected - 1, 0)
            return true
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if results.indices.contains(selected) { open(results[selected], reveal: event.modifierFlags.contains(.command)) }
            return true
        default:
            return false
        }
    }

    /// Before you type: the apps you opened last, and the quick actions.
    private func baseResults() -> [SearchResult] {
        let recent = settings.values.search.recent.filter(Apps.exists).prefix(6).map {
            SearchResult(id: "app:" + $0, kind: .app, title: Apps.name(of: $0), path: $0)
        }
        return Self.inShownOrder(Array(recent) + Array(actions(for: "").prefix(6)))
    }

    /// The bar shows the results in groups (actions, apps, files…): the arrows walk in that same order.
    static func inShownOrder(_ list: [SearchResult]) -> [SearchResult] {
        list.enumerated().sorted { $0.element.kind != $1.element.kind ? $0.element.kind < $1.element.kind : $0.offset < $1.offset }.map(\.element)
    }

    private func changed() {
        pending?.cancel()
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            fileQuery?.stop()
            isLooking = false
            fileResults = []
            results = baseResults()
            selected = 0
            return
        }
        // Apps, sums and actions at once; files a moment later, when typing pauses.
        fileResults = fileResults.filter { $0.title.localizedCaseInsensitiveContains(text) }
        combine(text)
        // Also for something like "2024-12": it looks like a sum, but can be the name of a file.
        guard settings.values.search.searchesFiles, text.count >= 2 else { fileQuery?.stop(); isLooking = false; return }
        isLooking = true
        let item = DispatchWorkItem { [weak self] in self?.findFiles(text) }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: item)
    }

    static func results(for text: String, apps: [AppIndex.App], actions: [SearchResult], recent: [String], dutch: Bool) -> [SearchResult] {
        var list: [SearchResult] = []
        if let value = Calculator.evaluate(text) {
            list.append(SearchResult(id: "sum", kind: .sum, title: "= " + Calculator.format(value, dutch: dutch), subtitle: L("Return copies the answer")))
        }
        list += actions
        // No app has a name this long; comparing a pasted page with every app would only make typing slow.
        guard text.count <= 80 else { return list }
        let query = text.lowercased()
        let found = apps.compactMap { app -> SearchResult? in
            var score = AppIndex.score(app, lowered: query)
            guard score > 0 else { return nil }
            if let at = recent.firstIndex(of: app.path) { score += 150 - at * 5 }
            return SearchResult(id: "app:" + app.path, kind: .app, title: app.name, path: app.path, score: score)
        }
        list += found.sorted { $0.score != $1.score ? $0.score > $1.score : $0.title < $1.title }.prefix(8)
        return list
    }

    private func combine(_ text: String) {
        let oldID = results.indices.contains(selected) ? results[selected].id : nil
        var list = Self.results(for: text, apps: AppIndex.apps, actions: actions(for: text), recent: settings.values.search.recent, dutch: settings.isDutch)
        let taken = Set(list.compactMap(\.path))
        list += fileResults.filter { !taken.contains($0.path ?? "") }.prefix(12)
        results = Self.inShownOrder(list)
        selected = results.firstIndex(where: { $0.id == oldID }) ?? 0
    }

    /// Quick actions whose words match. With an empty text: a few useful ones.
    private func actions(for text: String) -> [SearchResult] {
        let q = text.lowercased()
        guard q.count <= 80 else { return [] }
        func matches(_ words: [String]) -> Bool { q.isEmpty || words.contains { $0.lowercased().hasPrefix(q) || (q.count >= 3 && $0.lowercased().contains(q)) } }
        var list: [SearchResult] = []
        let my = settings.values.myDock.isOn
        let toggle = my ? L("Hide My Dock") : L("Show My Dock")
        if matches([toggle, "dock", "my dock", "mijn dock"]) {
            list.append(SearchResult(id: "act:dock", kind: .action, title: toggle, subtitle: "Dockiko", symbol: "dock.rectangle", action: .toggleMyDock))
        }
        let s = settings.values
        for profile in s.profiles where profile.id != s.activeProfile {
            guard matches([profile.name, "profile", "profiel", L("Profile")]) else { continue }
            list.append(SearchResult(id: "prof:" + profile.id.uuidString, kind: .action, title: L("Use profile %@", profile.name), subtitle: L("My Dock"),
                                     path: profile.id.uuidString, symbol: "rectangle.stack", action: .useProfile))
        }
        if !q.isEmpty, !s.dockLocked, matches([L("Tidy up my Dock"), "tidy", "order", "sort", "clean", "opruimen", "ordenen", "ordineer", "sorteer", "netjes"]) {
            list.append(SearchResult(id: "act:tidy", kind: .action, title: L("Tidy up my Dock"), subtitle: L("My Dock"), symbol: "wand.and.stars", action: .tidyMyDock))
        }
        if matches([L("Settings of the Dock of macOS"), "dock", "size", "grootte", "hide", "verbergen"]) {
            list.append(SearchResult(id: "act:real", kind: .action, title: L("Settings of the Dock of macOS"), subtitle: "Dockiko", symbol: "slider.horizontal.3", action: .openRealDock))
        }
        if matches(["Dockiko", L("Settings"), "settings", "instellingen"]) {
            list.append(SearchResult(id: "act:settings", kind: .action, title: L("Open Dockiko"), subtitle: "Dockiko", symbol: "gearshape", action: .openSettings))
        }
        if !q.isEmpty {
            for member in Family.members {
                guard let path = Family.path(member), matches([member.name] + member.words) else { continue }
                list.append(SearchResult(id: "fam:" + member.name, kind: .action, title: L("Open %@", member.name), subtitle: L("Family of Dockiko"),
                                         path: path, symbol: member.symbol, action: .openApp))
            }
        }
        return list
    }

    /// Files and folders in your home folder, through the index of macOS. Stops at 40.
    private func findFiles(_ text: String) {
        fileQuery?.stop()
        let query = NSMetadataQuery()
        // A whole page pasted in is no name of a file: the index gets at most the first 100 letters.
        let escaped = String(text.prefix(100)).replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "?", with: "")
        guard !escaped.isEmpty else { isLooking = false; return }
        query.predicate = NSPredicate(format: "%K LIKE[cd] %@", NSMetadataItemFSNameKey, "*\(escaped)*")
        query.searchScopes = [NSMetadataQueryUserHomeScope]
        query.sortDescriptors = [NSSortDescriptor(key: NSMetadataItemContentModificationDateKey, ascending: false)]
        if let fileObserver { NotificationCenter.default.removeObserver(fileObserver) }
        // Each query removes only its own listener: an older one that finishes late must not remove the new one.
        var own: NSObjectProtocol?
        own = NotificationCenter.default.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: query, queue: .main) { [weak self] _ in
            if let own { NotificationCenter.default.removeObserver(own) }
            if let self, let own, self.fileObserver === own { self.fileObserver = nil }
            query.disableUpdates()
            query.stop()
            guard let self, self.fileQuery === query, self.query.trimmingCharacters(in: .whitespacesAndNewlines) == text else { return }
            self.isLooking = false
            var found: [SearchResult] = []
            for index in 0..<min(query.resultCount, 60) {
                guard let item = query.result(at: index) as? NSMetadataItem, let path = item.value(forAttribute: NSMetadataItemPathKey) as? String,
                      !path.hasSuffix(".app"), !path.contains("/Library/"), !path.contains("/."), !path.contains(".noindex/") else { continue }
                // The index of macOS skips signs like "-": "saf" would find "links-afgerond". Only real matches.
                guard (path as NSString).lastPathComponent.localizedStandardContains(text) else { continue }
                let type = item.value(forAttribute: "kMDItemContentType") as? String
                let folder = type == "public.folder"
                let home = FileManager.default.homeDirectoryForCurrentUser.path
                let place = (path as NSString).deletingLastPathComponent.replacingOccurrences(of: home, with: "~")
                found.append(SearchResult(id: "file:" + path, kind: folder ? .folder : .file, title: (path as NSString).lastPathComponent, subtitle: place, path: path))
                if found.count >= 12 { break }
            }
            self.fileResults = found.sorted { $0.kind < $1.kind }
            self.combine(text)
        }
        fileObserver = own
        fileQuery = query
        if !query.start() { fileQuery = nil; isLooking = false }
    }

    func open(_ result: SearchResult, reveal: Bool = false) {
        switch result.kind {
        case .sum:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(result.title.replacingOccurrences(of: "= ", with: ""), forType: .string)
            hide()
        case .action:
            hide()
            switch result.action {
            case .toggleMyDock:
                if settings.values.myDock.isOn { settings.change { $0.myDock.isOn = false } } else { MyDock.shared.turnOn() }
            case .openSettings: AppDelegate.shared?.openWindow(tab: .myDock)
            case .openRealDock: AppDelegate.shared?.openWindow(tab: .realDock)
            case .tidyMyDock: MyDock.showTidy()
            case .openApp: if let path = result.path { Apps.open(path) }
            case .useProfile:
                if let text = result.path, let id = UUID(uuidString: text) { settings.change { Profiles.use(id, in: &$0) } }
            case nil: break
            }
        case .app, .folder, .file:
            guard let path = result.path else { return }
            hide()
            if reveal { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]); return }
            if result.kind == .app {
                Apps.open(path)
                settings.changeQuietly { s in
                    s.search.recent.removeAll { $0 == path }
                    s.search.recent.insert(path, at: 0)
                    s.search.recent = Array(s.search.recent.prefix(20))
                }
            } else {
                NSWorkspace.shared.open(URL(fileURLWithPath: path))
            }
        }
    }
}

/// A window that takes the keyboard without bringing Dockiko's other windows to the front.
final class SearchPanel: NSPanel, NSWindowDelegate {
    var onLoseFocus: () -> Void = {}

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 660, height: 520), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        delegate = self
    }
    override var canBecomeKey: Bool { true }
    func windowDidResignKey(_ notification: Notification) { onLoseFocus() }
}

// MARK: - How it looks

struct SearchView: View {
    @ObservedObject var search: Search
    @ObservedObject var settings: AppSettings
    @FocusState private var focused: Bool

    var body: some View {
        let theme = settings.values.myDock.theme, dark = DockBackground.isDark(theme)
        let ink = dark ? Color.white : Color.black
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 0) {
                if !search.results.isEmpty {
                    ScrollViewReader { scroller in
                        ScrollView {
                            sections(ink: ink, dark: dark)
                                .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 6)
                        }
                        .frame(maxHeight: 380)
                        .fixedSize(horizontal: false, vertical: true)
                        .onChange(of: search.selected) { index in
                            if search.results.indices.contains(index) { scroller.scrollTo(search.results[index].id) }
                        }
                    }
                    Rectangle().fill(ink.opacity(0.12)).frame(height: 1).padding(.horizontal, 14)
                } else if !search.isLooking, !search.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(L("Nothing found. Try fewer letters, or another word."))
                        .font(.system(size: 13)).foregroundColor(ink.opacity(0.6))
                        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 4)
                }
                field(ink: ink)
            }
            // Here is text to read: the clear glass would let too much through.
            .background(DockBackground(theme: theme, corner: 22, blur: !settings.values.calm,
                                       glass: settings.values.myDock.glass == .blur ? .blur : .real, glassTint: settings.values.myDock.glassTint))
            .padding(18)
            .offset(y: search.appearing ? 0 : 26)
            .opacity(search.appearing ? 1 : 0)
        }
        .onChange(of: search.isVisible) { visible in if visible { focused = true } }
        .onAppear { focused = true }
    }

    private func field(ink: Color) -> some View {
        HStack(spacing: 12) {
            // Not a magnifying glass on its own: a little Dock with a dot that searches.
            Image(systemName: "dock.rectangle").font(.system(size: 20, weight: .semibold)).foregroundColor(ink.opacity(0.75))
            // The hint is drawn here: macOS gives its own the colour of light or dark mode, not of the theme (pale on orange).
            ZStack(alignment: .leading) {
                if search.query.isEmpty {
                    Text(L("Find apps, files, folders, or do a sum")).foregroundColor(ink.opacity(0.65)).lineLimit(1)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                TextField("", text: $search.query).textFieldStyle(.plain).foregroundColor(ink).focused($focused)
                    .accessibilityLabel(L("Find apps, files, folders, or do a sum"))
            }
            .font(.system(size: 22, weight: .regular))
            Text(settings.values.search.hotKey.title).font(.caption.weight(.medium)).foregroundColor(ink.opacity(0.65))
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 6).strokeBorder(ink.opacity(0.25)))
        }
        .padding(.horizontal, 18).frame(height: 62)
    }

    @ViewBuilder private func sections(ink: Color, dark: Bool) -> some View {
        let groups = Dictionary(grouping: Array(search.results.enumerated()), by: { $0.element.kind })
        VStack(alignment: .leading, spacing: 10) {
            ForEach(groups.keys.sorted(), id: \.self) { kind in
                let items = groups[kind] ?? []
                VStack(alignment: .leading, spacing: 4) {
                    Text(kind.title.uppercased()).font(.system(size: 10.5, weight: .semibold)).tracking(0.6).foregroundColor(ink.opacity(0.5)).padding(.leading, 6)
                    if kind == .app {
                        // Apps as tiles, like in a Dock.
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                            ForEach(items, id: \.element.id) { index, result in tile(result, index: index, ink: ink) }
                        }
                    } else {
                        ForEach(items, id: \.element.id) { index, result in row(result, index: index, ink: ink) }
                    }
                }
            }
        }
    }

    private func tile(_ result: SearchResult, index: Int, ink: Color) -> some View {
        let on = index == search.selected
        return VStack(spacing: 5) {
            if let path = result.path { AppIcon(path: path, small: true).frame(width: 46, height: 46) }
            Text(result.title).font(.system(size: 11)).lineLimit(1).truncationMode(.tail).foregroundColor(ink)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(ink.opacity(on ? 0.16 : 0)))
        .contentShape(Rectangle())
        .onTapGesture { search.open(result) }
        .onHover { if $0, search.mouseMoved { search.selected = index } }
        .id(result.id)
        .accessibilityLabel(result.title)
        .accessibilityAddTraits(.isButton)
    }

    private func row(_ result: SearchResult, index: Int, ink: Color) -> some View {
        let on = index == search.selected
        return HStack(spacing: 10) {
            Group {
                if result.kind == .sum {
                    Image(systemName: "plus.forwardslash.minus").font(.system(size: 17, weight: .semibold))
                } else if let symbol = result.symbol {
                    Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                } else if let path = result.path {
                    Image(nsImage: SearchIcons.icon(path)).resizable().interpolation(.high)
                }
            }
            .foregroundColor(ink.opacity(0.85)).frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(result.title).font(.system(size: result.kind == .sum ? 20 : 14, weight: result.kind == .sum ? .semibold : .regular)).lineLimit(1).foregroundColor(ink)
                if !result.subtitle.isEmpty { Text(result.subtitle).font(.system(size: 11)).lineLimit(1).truncationMode(.middle).foregroundColor(ink.opacity(0.55)) }
            }
            Spacer(minLength: 0)
            if on { Image(systemName: "return").font(.system(size: 11, weight: .semibold)).foregroundColor(ink.opacity(0.5)) }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ink.opacity(on ? 0.16 : 0)))
        .contentShape(Rectangle())
        .onTapGesture { search.open(result) }
        .onHover { if $0, search.mouseMoved { search.selected = index } }
        .id(result.id)
        .accessibilityLabel(result.title)
        .accessibilityAddTraits(.isButton)
    }
}

/// Icons of results, kept for the next key press: the list is drawn again at every letter and arrow key.
/// Exactly the icon Finder shows for that path (a link keeps its arrow), only looked up once.
enum SearchIcons {
    nonisolated(unsafe) private static var icons: [String: NSImage] = [:]

    static func icon(_ path: String) -> NSImage {
        if let icon = icons[path] { return icon }
        let icon = NSWorkspace.shared.icon(forFile: path)
        if icons.count > 300 { icons.removeAll() }
        icons[path] = icon
        return icon
    }

    static func forget() { icons.removeAll() }
}
