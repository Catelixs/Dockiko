import AppKit
import Combine
import SwiftUI

// My Dock: a bar of Dockiko itself at the edge of the screen. It is an ordinary window, so it can look any way you like,
// next to the real Dock or in its place (the real Dock is then only hidden through its own setting).

enum DockTheme: String, Codable, CaseIterable, Identifiable {
    case sun, glass, night, wallpaper, match, own
    var id: String { rawValue }
    var title: String {
        switch self {
        case .sun: return L("Sun")
        case .glass: return L("Glass")
        case .night: return L("Night")
        case .wallpaper: return L("Wallpaper")
        case .match: return L("Match")
        case .own: return L("Own")
        }
    }
}

/// What an icon in My Dock does when you open its app.
enum OpenEffect: String, Codable, CaseIterable, Identifiable {
    case bounce, hop, pop, wiggle, glow, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bounce: return L("Bounce")
        case .hop: return L("One big jump")
        case .pop: return L("Pop")
        case .wiggle: return L("Wiggle")
        case .glow: return L("Glow")
        case .none: return L("Nothing")
        }
    }
    /// Glow does not move, so it stays when the Mac is set to reduce motion.
    var moves: Bool { self != .glow && self != .none }
}

/// How one icon moves right now: up from the edge, bigger, turned, or with a light around it.
struct TileMotion: Equatable {
    var lift = 0.0
    var scale = 1.0
    var angle = 0.0
    var glow = 0.0
}

/// Room between apps in My Dock: an empty space, or a thin line.
enum SpaceKind: String, Codable, CaseIterable, Identifiable {
    case space, line, label
    var id: String { rawValue }
    var title: String {
        switch self {
        case .space: return L("Empty space")
        case .line: return L("Line")
        case .label: return L("Label")
        }
    }
}

/// One place in My Dock: an app, a folder with apps, or room between them.
struct DockEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    /// The app; nil for a folder or a space.
    var path: String?
    /// The apps in a folder.
    var apps: [String] = []
    /// Room between apps; nil for an app or a folder.
    var space: SpaceKind?
    /// A folder of the Mac, such as Downloads: its files show in a menu. Nil for anything else.
    var place: String?
    /// The Trash, as in the real Dock, but here it can go anywhere.
    var isTrash = false

    var isFolder: Bool { path == nil && space == nil && place == nil && !isTrash }
    /// What to call it in a list or a menu.
    var title: String { isTrash ? L("Trash") : space == .label ? (name.isEmpty ? L("Label") : name) : space?.title ?? name }

    static func app(_ path: String) -> DockEntry { DockEntry(name: Apps.name(of: path), path: path) }
    static func folder(_ name: String, _ apps: [String] = []) -> DockEntry { DockEntry(name: name, path: nil, apps: apps) }
    static func place(_ folder: String) -> DockEntry {
        var entry = DockEntry(name: FileManager.default.displayName(atPath: folder), path: nil)
        entry.place = folder
        return entry
    }
    static var trash: DockEntry {
        var entry = DockEntry(name: "", path: nil)
        entry.isTrash = true
        return entry
    }
    static func spacer(_ kind: SpaceKind, _ name: String = "") -> DockEntry { DockEntry(name: kind == .label ? name : "", path: nil, space: kind) }

    init(id: UUID = UUID(), name: String, path: String?, apps: [String] = [], space: SpaceKind? = nil) {
        (self.id, self.name, self.path, self.apps, self.space) = (id, name, path, apps, space)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID())
        name = String(c.value(.name, "").prefix(60))
        path = c.value(.path, nil as String?)
        apps = Array(c.value(.apps, [String]()).prefix(200))
        space = c.value(.space, nil as SpaceKind?)
        place = c.value(.place, nil as String?).flatMap(Places.clean)
        isTrash = c.value(.isTrash, false)
        if isTrash { (name, path, apps, space, place) = ("", nil, [], nil, nil) }
        if place != nil { (path, apps, space) = (nil, [], nil) }
        // A space is only room (a label only has its name): never an app or a folder at the same time.
        if let space { (path, apps) = (nil, []); if space != .label { name = "" } else { name = String(name.prefix(30)) } }
    }
}

/// How an open app is marked under its icon.
enum DotStyle: String, Codable, CaseIterable, Identifiable {
    case glow, spark, heart, rainbow, trio, dot, line, own, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .glow: return L("Soft light")
        case .spark: return L("Sparkle")
        case .heart: return L("Heart")
        case .rainbow: return L("Rainbow")
        case .trio: return L("Three dots")
        case .dot: return L("Dot")
        case .line: return L("Line")
        case .own: return L("Your own picture")
        case .none: return L("None")
        }
    }

    /// How high the mark is under an icon of this size (at the side of the screen: how wide).
    func height(size: Double) -> Double {
        switch self {
        case .spark, .heart: return min(max(size * 0.2, 8), 14)
        case .own: return min(max(size * 0.26, 10), 22)
        case .none: return 0
        default: return 4.5
        }
    }

    /// Most icons have an empty edge of their own; the mark may use it.
    private static let iconEdge = 0.09
    private static func air(_ size: Double) -> Double { min(max(size * 0.07, 3), 5) }

    /// Room between the icon and the edge of the bar: enough for the mark with some air on both sides.
    func room(size: Double) -> Double { max(size * 0.16, height(size: size) + 2 * Self.air(size) - size * Self.iconEdge) }

    /// Room between the icon and its name.
    func nameGap(size: Double) -> Double { self == .none ? 8 : max(8, height(size: size) + 1.5 * Self.air(size) - size * Self.iconEdge) }

    /// Where the middle of the mark is, counted from the icon: in the middle of the room there is.
    func middle(size: Double, names: Bool) -> Double {
        guard names else { return (room(size: size) - size * Self.iconEdge) / 2 }
        let gap = nameGap(size: size)
        return gap <= 8 ? 4 : (gap - size * Self.iconEdge) / 2
    }
}

/// What an icon does while the mouse is over it.
enum HoverEffect: String, Codable, CaseIterable, Identifiable {
    case magnify, rise, wave, tilt, glow, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .magnify: return L("Bigger")
        case .rise: return L("Rise")
        case .wave: return L("Wave")
        case .tilt: return L("Tilt")
        case .glow: return L("Light up")
        case .none: return L("Nothing")
        }
    }

    /// How the icon at `distance` places from the one under the mouse looks; the scale changes the room it takes.
    func pose(distance d: Double) -> (scale: Double, motion: TileMotion) {
        switch self {
        case .magnify: return (1 + 0.55 * max(0, 1 - d / 2.2), TileMotion())
        case .rise: return (1, TileMotion(lift: d == 0 ? 0.32 : d == 1 ? 0.08 : 0))
        case .wave: return (1, TileMotion(lift: d < 3 ? 0.38 * cos(d * .pi / 6) : 0, scale: d == 0 ? 1.08 : 1))
        case .tilt: return (1, d == 0 ? TileMotion(scale: 1.14, angle: -9) : TileMotion())
        case .glow: return (1, d == 0 ? TileMotion(scale: 1.1, glow: 1) : TileMotion())
        case .none: return (1, TileMotion())
        }
    }
}

struct MyDockSettings: Codable, Equatable {
    /// More tiles than this fit on no screen; loading keeps only this many, so adding stops here too.
    static let maxEntries = 200

    /// Something new comes at the end, but before the Trash when that is last: nobody looks for an app behind the Trash.
    mutating func add(_ entry: DockEntry) { entries.insert(entry, at: entries.last?.isTrash == true ? entries.count - 1 : entries.count) }
    var isOn = false
    var edge = DockEdge.bottom
    var theme = DockTheme.sun
    var iconSize = 48.0
    /// Something happens to the icon under the mouse; what is `hover`.
    var magnifies = true
    var hover = HoverEffect.magnify
    var openEffect = OpenEffect.bounce
    var showsRunning = true
    var entries: [DockEntry] = []
    /// The apps of the real Dock were taken over once.
    var isFilled = false
    var hidesRealDock = false
    /// My Dock slides away, and comes back when the mouse goes to its edge of the screen.
    var autoHides = false
    /// The screen My Dock is on (its key); nil: the main screen. A screen that is gone falls back to the main one.
    var screen: String?
    /// How the real Dock hid before My Dock hid it, to put back.
    var realHidingBefore: RealHiding?
    /// From a version before 24 Dec 2026 that only kept auto-hide: worked into realHidingBefore at the start.
    var oldAutohideBefore: Bool?
    /// The look "Find match" made from the wallpaper.
    var match: MatchedLook?
    /// Your own two colours (theme Own).
    var own = MatchedLook(top: 0xFFC83D, bottom: 0xFF6A3D, dark: false)
    var followsWallpaper = true
    // More ways to change the look ("More to change").
    /// How much you see of the bar behind the icons: 1 is the full theme.
    var opacity = 1.0
    /// How round the corners are: 0 square, 1 as before, more is rounder.
    var roundness = 1.0
    /// Room between the icons, as a part of their size.
    var spacing = 0.18
    var dots = DotStyle.glow
    /// How strong the shadow under the bar is: 0 none, 1 as before.
    var shadow = 1.0
    /// Blurs what is behind the bar, seen where the bar is see-through.
    var blur = true
    /// The edge around the bar: its thickness (0: none) and colour (nil: white, as the theme has it).
    var border = 1.0
    var borderColour: UInt32?
    /// What the theme Glass is made of, and a colour in the real glass (nil: none).
    var glass = DockGlass.blur
    var glassTint: UInt32?
    /// The name of each app under its icon.
    var showsNames = false
    /// The Trash fills up with what is in it.
    var showsTrashLevel = true
    /// How it moves.
    var movement = Movement()
    /// A My Dock on every screen, instead of one.
    var everyScreen = false

    static let sizes = 32.0...96.0
    static let opacities = 0.25...1.0
    static let roundnesses = 0.0...1.3
    static let spacings = 0.04...0.5
    static let shadows = 0.0...2.0
    static let borders = 0.0...4.0

    static func clamp(_ value: Double, _ range: ClosedRange<Double>, else fallback: Double) -> Double {
        value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : fallback
    }

    init() {}

    private enum OldKeys: String, CodingKey { case bounces, realAutohideBefore }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = MyDockSettings()
        isOn = c.value(.isOn, d.isOn)
        edge = c.value(.edge, d.edge)
        theme = c.value(.theme, d.theme)
        iconSize = min(max(c.value(.iconSize, d.iconSize), Self.sizes.lowerBound), Self.sizes.upperBound)
        if !iconSize.isFinite { iconSize = d.iconSize }
        magnifies = c.value(.magnifies, d.magnifies)
        hover = c.value(.hover, d.hover)
        if hover == .none { (hover, magnifies) = (d.hover, false) }
        // Older versions had one switch for bouncing: off stays off.
        let old = try? decoder.container(keyedBy: OldKeys.self)
        let oldBounces = old.flatMap { try? $0.decodeIfPresent(Bool.self, forKey: .bounces) }
        openEffect = c.value(.openEffect, oldBounces == false ? .none : d.openEffect)
        oldAutohideBefore = c.value(.oldAutohideBefore, nil as Bool?) ?? old.flatMap { try? $0.decodeIfPresent(Bool.self, forKey: .realAutohideBefore) }
        showsRunning = c.value(.showsRunning, d.showsRunning)
        entries = Array(c.value(.entries, d.entries).prefix(Self.maxEntries))
        isFilled = c.value(.isFilled, d.isFilled)
        hidesRealDock = c.value(.hidesRealDock, d.hidesRealDock)
        autoHides = c.value(.autoHides, d.autoHides)
        screen = c.value(.screen, d.screen)
        realHidingBefore = c.value(.realHidingBefore, d.realHidingBefore)
        if realHidingBefore != nil { oldAutohideBefore = nil }
        match = c.value(.match, d.match)
        own = c.value(.own, d.own)
        followsWallpaper = c.value(.followsWallpaper, d.followsWallpaper)
        opacity = Self.clamp(c.value(.opacity, d.opacity), Self.opacities, else: d.opacity)
        roundness = Self.clamp(c.value(.roundness, d.roundness), Self.roundnesses, else: d.roundness)
        spacing = Self.clamp(c.value(.spacing, d.spacing), Self.spacings, else: d.spacing)
        dots = c.value(.dots, d.dots)
        shadow = Self.clamp(c.value(.shadow, d.shadow), Self.shadows, else: d.shadow)
        blur = c.value(.blur, d.blur)
        border = Self.clamp(c.value(.border, d.border), Self.borders, else: d.border)
        borderColour = c.value(.borderColour, d.borderColour).map { $0 & 0xFFFFFF }
        glass = c.value(.glass, d.glass)
        glassTint = c.value(.glassTint, nil as UInt32?).map { $0 & 0xFFFFFF }
        showsNames = c.value(.showsNames, d.showsNames)
        showsTrashLevel = c.value(.showsTrashLevel, d.showsTrashLevel)
        everyScreen = c.value(.everyScreen, d.everyScreen)
        movement = c.value(.movement, d.movement)
        if theme == .match && match == nil { theme = d.theme }
    }

    /// What happens under the mouse, with Nothing when it is off.
    var underMouse: HoverEffect {
        get { magnifies ? hover : .none }
        set { if newValue == .none { magnifies = false } else { (magnifies, hover) = (true, newValue) } }
    }

    /// A colour that goes with the theme, for the marks under open apps.
    var accent: UInt32 {
        switch theme {
        case .sun: return 0xFF7A2F
        case .glass: return 0x3D9BFF
        case .night: return 0xB9A8FF
        case .wallpaper: return 0xFFC83D
        case .match: return match?.top ?? 0xFFC83D
        case .own: return own.top
        }
    }
}

/// Names and icons of apps, kept so the bar does not ask the disk again and again.
enum Apps {
    private static var icons: [String: NSImage] = [:]
    /// Icons drawn only small so far, for a list. My Dock needs the big picture too, which takes most of the time.
    private static var smallIcons: [String: NSImage] = [:]
    /// What an app looked like on the disk when its icon was drawn.
    private static var marks: [String: [Int]] = [:]

    static func name(of path: String) -> String {
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    /// `small`: shown at most 64 points big.
    static func icon(_ path: String, small: Bool = false) -> NSImage {
        if let icon = icons[path] ?? (small ? smallIcons[path] : nil) { return icon }
        // Some apps, such as Safari, are a link to the real place: without following it the icon gets an arrow.
        let icon = drawn(NSWorkspace.shared.icon(forFile: URL(fileURLWithPath: path).resolvingSymlinksInPath().path), sizes: small ? [64, 128] : [64, 128, 288])
        if icons.count + smallIcons.count > 200 { forgetIcons() }
        if small { smallIcons[path] = icon } else { (icons[path], smallIcons[path]) = (icon, nil) }
        marks[path] = mark(path)
        return icon
    }

    /// Which files these are and when they last changed. An update puts other files there, another icon changes the folder.
    private static func mark(_ path: String) -> [Int] {
        ["", "/Contents", "/Contents/Info.plist"].flatMap { part -> [Int] in
            var info = stat()
            guard stat(path + part, &info) == 0 else { return [0] }
            return [Int(info.st_ino), info.st_ctimespec.tv_sec, info.st_ctimespec.tv_nsec]
        }
    }

    /// The icon as pictures in three sizes. The icon macOS gives asks another process again for every size it is
    /// shown in: an icon that grows under the mouse, or a size slider, then waits for that at every step.
    static func drawn(_ icon: NSImage, sizes: [Int] = [64, 128, 288]) -> NSImage {
        let side = 144.0, image = NSImage(size: NSSize(width: side, height: side))
        for pixels in sizes {
            // Display P3: the bright colours of icons stay as bright as macOS shows them.
            guard let space = CGColorSpace(name: CGColorSpace.displayP3),
                  let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return icon }
            context.interpolationQuality = .high
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            icon.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
            NSGraphicsContext.restoreGraphicsState()
            guard let picture = context.makeImage() else { return icon }
            let rep = NSBitmapImageRep(cgImage: picture)
            rep.size = image.size
            image.addRepresentation(rep)
        }
        return image
    }

    /// Another icon was set somewhere (see `IconWatch`): look again the next time.
    static func forgetIcons() {
        icons.removeAll()
        smallIcons.removeAll()
        marks.removeAll()
    }

    /// Only the icons of apps that are not the same as when they were drawn: the others need no new drawing.
    static func forgetChangedIcons() {
        for (path, mark) in marks where Self.mark(path) != mark { (icons[path], smallIcons[path], marks[path]) = (nil, nil, nil) }
    }

    static func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: path) }

    /// Opens an app, or brings it to the front with its windows.
    static func open(_ path: String) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: config) { _, error in
            if error != nil { DispatchQueue.main.async { NSSound.beep() } }
        }
    }
}

/// The apps with a window or a Dock tile that are open now. Asking macOS costs a question to another process per app,
/// far too slow for every picture while a slider moves: so it is asked again only after an app opened or quit, or after 2 seconds.
enum OpenApps {
    struct App { let path: String?, id: String?, name: String?, app: NSRunningApplication }
    private static var kept: [App] = []
    private static var askedAt = -Double.infinity
    /// How often macOS was asked, for the self-test.
    private(set) static var asked = 0

    static var list: [App] {
        let now = ProcessInfo.processInfo.systemUptime
        if now - askedAt > 2 {
            (askedAt, asked) = (now, asked + 1)
            kept = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
                .map { App(path: $0.bundleURL?.path, id: $0.bundleIdentifier, name: $0.localizedName, app: $0) }
        }
        return kept
    }

    static func forget() { askedAt = -Double.infinity }
}

/// A tile in the bar: a kept app or folder, or an app that is open but not kept.
struct DockTile: Identifiable, Equatable {
    var id: String
    var entry: DockEntry?
    var path: String?
    var name: String
    var isRunning = false
    /// A thin line before it: between your apps and the open ones.
    var lineBefore = false
}

/// The colours of the wallpaper, for the Wallpaper and Match themes. With Velieko: of the video it shows.
final class WallpaperColour: ObservableObject {
    static let shared = WallpaperColour()
    @Published private(set) var palette = WallpaperPalette()
    var colour: NSColor { palette.average }
    private var lastKey: String?
    private var observers: [Any] = []

    func start() {
        guard observers.isEmpty else { return }
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.refreshIfNeeded() })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.refreshIfNeeded() })
        // The wallpaper can change without telling: look now and then, which costs almost nothing when it stayed the same.
        let look = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refreshIfNeeded() }
        look.tolerance = 5
        observers.append(look)
        refresh()
    }

    /// Only when a theme uses the wallpaper and something shows it.
    private func refreshIfNeeded() {
        let s = AppSettings.shared.values
        guard [.wallpaper, .match].contains(s.myDock.theme), s.myDock.isOn || s.search.isOn else { return }
        refresh()
    }

    private var isRefreshing = false
    private var waiting: [() -> Void] = []

    /// Looks where the wallpaper comes from (Velieko or macOS) and measures it again when that changed.
    /// One at a time: who asks meanwhile gets the answer of the one that is busy. Call on the main thread.
    func refresh(then: (() -> Void)? = nil) {
        if let then { waiting.append(then) }
        guard !isRefreshing else { return }
        guard let screen = NSScreen.screens.first else { return answer() }
        isRefreshing = true
        // What needs the screen is asked here, on the main thread; measuring happens elsewhere.
        let screenKey = screen.key, desktop = NSWorkspace.shared.desktopImageURL(for: screen), last = lastKey
        DispatchQueue.global(qos: .utility).async {
            let source = WallpaperSource.now(screen: screenKey, desktop: desktop)
            let key = source?.key
            let found = key != nil && key != last ? source?.palette() : nil
            DispatchQueue.main.async {
                self.isRefreshing = false
                if found != nil { self.lastKey = key }
                if let found, found != self.palette {
                    self.palette = found
                    MyDock.shared.followWallpaper(found)
                }
                self.answer()
            }
        }
    }

    private func answer() {
        let all = waiting
        waiting = []
        all.forEach { $0() }
    }
}

/// Behind My Dock and the search bar: the same theme for both.
struct DockBackground: View {
    let theme: DockTheme
    var corner: Double = 18
    /// To show an idea that is not chosen yet; otherwise the one in the settings.
    var match: MatchedLook?
    var shadow = 1.0
    /// Glass and Wallpaper blur what is behind them; off when the bar puts its own blur below.
    var blur = true
    var border = 1.0
    var borderColour: UInt32?
    /// Your own two colours to show (a ready-made look); otherwise the ones in the settings.
    var own: MatchedLook?
    /// What Glass is made of, for a look that is not chosen yet; otherwise the one in the settings.
    var glass: DockGlass?
    var glassTint: UInt32?
    @ObservedObject private var wallpaper = WallpaperColour.shared

    static func isDark(_ theme: DockTheme, wallpaper: NSColor = WallpaperColour.shared.colour) -> Bool {
        switch theme {
        case .sun: return false
        case .night: return true
        case .glass: return NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        case .wallpaper:
            let c = wallpaper.usingColorSpace(.sRGB) ?? wallpaper
            return 0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent < 0.62
        case .match: return AppSettings.shared.values.myDock.match?.dark ?? false
        case .own: return AppSettings.shared.values.myDock.own.dark
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack {
            switch theme {
            case .sun:
                LinearGradient(colors: [Color(hex: 0xFFC83D), Color(hex: 0xFF8A3D), Color(hex: 0xFF6A3D)], startPoint: .topLeading, endPoint: .bottomTrailing).opacity(0.94)
                RadialGradient(colors: [.white.opacity(0.35), .clear], center: .topLeading, startRadius: 0, endRadius: 260)
            case .glass:
                let my = AppSettings.shared.values.myDock, kind = (glass ?? my.glass).shown
                if blur, kind != .blur, #available(macOS 26, *) {
                    RealGlass(clear: kind == .clear, corner: corner)
                    // Drawn over it: macOS leaves its own tint out in a window that is not active, which My Dock never is.
                    // Thin, because more would hide what makes it glass.
                    if let tint = glass == nil ? my.glassTint : glassTint { Color(hex: tint).opacity(0.3) }
                } else {
                    if blur { Blur() }
                    Color.white.opacity(blur ? 0.06 : 0.3)
                }
            case .night:
                LinearGradient(colors: [Color(hex: 0x2A2170), Color(hex: 0x1A1442), Color(hex: 0x0F0B2A)], startPoint: .topLeading, endPoint: .bottomTrailing).opacity(0.95)
                RadialGradient(colors: [Color(hex: 0x8E7CFF).opacity(0.3), .clear], center: .top, startRadius: 0, endRadius: 240)
            case .wallpaper:
                if blur { Blur() }
                Color(nsColor: wallpaper.colour).opacity(0.62)
                LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom)
            case .match:
                let look = match ?? AppSettings.shared.values.myDock.match ?? MatchedLook(top: 0xFFC83D, bottom: 0xFF6A3D, dark: false)
                LinearGradient(colors: [Color(hex: look.top), Color(hex: look.bottom)], startPoint: .top, endPoint: .bottom).opacity(0.94)
                RadialGradient(colors: [.white.opacity(look.dark ? 0.16 : 0.4), .clear], center: .topLeading, startRadius: 0, endRadius: 260)
            case .own:
                let look = own ?? AppSettings.shared.values.myDock.own
                LinearGradient(colors: [Color(hex: look.top), Color(hex: look.bottom)], startPoint: .top, endPoint: .bottom).opacity(0.94)
                RadialGradient(colors: [.white.opacity(look.dark ? 0.16 : 0.4), .clear], center: .topLeading, startRadius: 0, endRadius: 260)
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(borderColour.map { Color(hex: $0) } ?? .white.opacity(theme == .night ? 0.16 : 0.38), lineWidth: border))
        .shadow(color: .black.opacity(min(0.25 * shadow, 0.6)), radius: 12 * max(shadow, 0.5), y: 4 * shadow)
    }

    /// Blurs what is behind the window.
    struct Blur: NSViewRepresentable {
        func makeNSView(context: Context) -> NSVisualEffectView {
            let view = NSVisualEffectView()
            (view.material, view.blendingMode, view.state) = (.hudWindow, .behindWindow, .active)
            return view
        }
        func updateNSView(_ view: NSVisualEffectView, context: Context) {}
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, opacity: opacity)
    }
}

// MARK: - The window

/// SwiftUI in a window that has a size of its own. Normally the view works out its smallest, best and biggest size
/// again after every change, over the whole page: that alone made sliders stutter.
final class PlainHosting<Content: View>: NSHostingView<Content> {
    required init(rootView: Content) {
        super.init(rootView: rootView)
        sizingOptions = []
    }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }
}

/// A window without a frame that never takes the keyboard away from the app you work in.
final class DockPanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 400, height: 120), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)))
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// macOS draws its clear glass only in a window that is in use; anywhere else it turns dull and blurred. My Dock is
    /// never in use, so it says it is a main window. The app you work in keeps the keyboard and its own main window.
    override var isMainWindow: Bool { true }
    func wakeGlass() { becomeMain() }
}

final class MyDock: ObservableObject {
    static let shared = MyDock()

    @Published private(set) var tiles: [DockTile] = []
    /// The size of the icons: the chosen one, or smaller when there are more apps than fit on the screen.
    @Published private(set) var size = 48.0
    /// The tile under the mouse (its name shows above it). No system tooltip: that one can stay hanging in the
    /// middle of the screen when another app's overlay (a cursor effect, say) makes macOS miss that the mouse left.
    @Published var hovered: String? {
        didSet { if hovered != nil && hoverWatch == nil { watchHover() } }
    }
    private var hoverWatch: Timer?
    #if DEBUG
    /// Pictures for the GitHub page (`--hover`): the icon stays "under the mouse" wherever the real mouse is.
    /// `--no-mouse`: the real mouse does nothing at all.
    var pinsHover = CommandLine.arguments.contains("--no-mouse")
    /// `--mouse-test`: only the mouse of the test counts.
    var testMouse: NSPoint?
    #endif
    private var mousePlace: NSPoint {
        #if DEBUG
        if let testMouse { return testMouse }
        #endif
        return NSEvent.mouseLocation
    }
    /// While a name shows, a few times a second: is the mouse still over My Dock? If not, the name goes, also when
    /// the "mouse left" message never came.
    private func watchHover() {
        hoverWatch = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            if self.hovered == nil { timer.invalidate(); self.hoverWatch = nil; return }
            #if DEBUG
            if self.pinsHover { return }
            #endif
            let mouse = self.mousePlace
            if !self.isOverBar(mouse) { self.hovered = nil }
        }
        hoverWatch?.tolerance = 0.05
    }
    /// The icon that plays its open effect, and how it stands right now.
    @Published var moving: String?
    @Published var motion = TileMotion()
    private var motionTurn = 0
    /// The screen of the tile under the mouse: with a My Dock on every screen, only that one magnifies.
    @Published var hoverScreen: String?
    /// The icon you drag to another place on My Dock itself (DockCarry.swift).
    @Published var carried: Carried?
    let carry = DockCarry()
    /// One My Dock per screen in use, by the key of the screen.
    private var panels: [String: DockPanel] = [:]
    private var isShown = false
    private var subscriptions = Set<AnyCancellable>()
    private var observers: [Any] = []
    let settings = AppSettings.shared

    func start() {
        settings.$values.map(\.myDock).removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] new in
            self?.update(new)
        }.store(in: &subscriptions)
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                OpenApps.forget()
                self?.appsChanged += 1
                self?.rebuild()
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            // Also after ⌥⌘D: whether the Dock of macOS hides now decides where My Dock goes.
            RealDock.shared.reload()
            self?.placeSoon()
        })
        RealDock.shared.whenBack = { [weak self] in self?.placeSoon() }
        // Nobody can reach the edge while the screens sleep: the mouse watch rests until they wake.
        observers.append(center.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.stopWatchingEdge()
        })
        observers.append(center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.watchEdge(self.slidesAway)
        })
        // Full screen comes and goes with a change of Space or of the app in front.
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self?.lookForFullScreen(); self?.place() }
            })
        }
        // The shortcut for My Dock: only one you chose, never in a test copy.
        HotKey.myDock.action = { [weak self] in self?.toggle() }
        settings.$values.map(\.myDockKey).removeDuplicates().receive(on: DispatchQueue.main).sink { key in
            if !AppInfo.isTest { HotKey.myDock.register(key.key) }
        }.store(in: &subscriptions)
        // Also needed without My Dock: the search bar can have the Match theme.
        WallpaperColour.shared.start()
        IconWatch.shared.start()
    }

    var options: MyDockSettings { settings.values.myDock }

    /// Turns My Dock on with the apps of the real Dock, the first time.
    func turnOn() {
        settings.change { prefs in
            if !prefs.myDock.isFilled { Self.fill(&prefs.myDock) }
            prefs.myDock.isOn = true
        }
    }

    /// The shortcut: My Dock on when it is off, off when it is on.
    func toggle() {
        if options.isOn { settings.change { $0.myDock.isOn = false } } else { turnOn() }
    }

    /// Calm mode: no animations and no blur.
    var isCalm: Bool { settings.values.calm }
    /// Locked: the bar itself adds, removes and moves nothing.
    var isLocked: Bool { settings.values.dockLocked }

    /// "Start again": the apps of the real Dock once more; on or off stays as it is.
    func startAgain() {
        lastRemoved = nil
        settings.change { Self.fill(&$0.myDock) }
    }

    static func fill(_ my: inout MyDockSettings) {
        var paths = RealDock.shared.domain.appsInDock.filter(Apps.exists)
        let finder = "/System/Library/CoreServices/Finder.app"
        if !paths.contains(finder) { paths.insert(finder, at: 0) }
        my.entries = Array(paths.prefix(30)).map(DockEntry.app) + [.trash]
        my.isFilled = true
    }

    private var profileSeen: UUID?

    private var updated: MyDockSettings?

    private func update(_ new: MyDockSettings) {
        forgetRemovedOnSwitch()
        realDockPart(new)
        let old = updated
        updated = new
        // Only the look or the size changed (a slider sends that many times a second): the apps are still the same.
        if let old, new.isOn, old.isOn, isShown, old.entries == new.entries, old.showsRunning == new.showsRunning,
           old.autoHides == new.autoHides, old.edge == new.edge, old.everyScreen == new.everyScreen, old.screen == new.screen {
            return place()
        }
        if new.isOn { show() } else { hide() }
        watchEdge(new.isOn && (new.autoHides || inFullScreen))
        if new.isOn { lookForFullScreen() }
        rebuild()
    }

    /// Hiding the real Dock is its own auto-hide setting, put back as it was.
    func realDockPart(_ new: MyDockSettings) {
        let real = RealDock.shared
        if new.isOn && new.hidesRealDock {
            if new.realHidingBefore == nil, !AppInfo.isTest {
                let before = Self.before(real.hiding, old: new.oldAutohideBefore, known: lastBefore)
                DispatchQueue.main.async { self.settings.changeQuietly { $0.myDock.realHidingBefore = before; $0.myDock.oldAutohideBefore = nil } }
            }
            // Hiding kept by an older version did not know about windows made small: then that stays as it is.
            changeRealDock(new.realHidingBefore?.keepsMinimize == false ? RealHiding(autohide: true, delay: 1000) : .forMyDock)
        } else if new.oldAutohideBefore != nil || new.realHidingBefore != nil {
            // The wait read now may be My Dock's own long one: that is never how it was.
            let before = new.realHidingBefore ?? RealHiding(autohide: new.oldAutohideBefore ?? false,
                                                            delay: AppInfo.isTest ? nil : real.hiding.delay.flatMap { $0 < 100 ? $0 : nil })
            lastBefore = before
            changeRealDock(before)
            DispatchQueue.main.async { self.settings.changeQuietly { $0.myDock.oldAutohideBefore = nil; $0.myDock.realHidingBefore = nil } }
        } else if pendingWish?.isForMyDock == true {
            // Hiding is no longer wanted. A wish to bring the real Dock back stays: clearing "before" above
            // comes here too, and must never cancel the way back.
            changeRealDock(nil)
        }
        let hides = new.isOn && new.hidesRealDock
        if real.myDockHides != hides { real.myDockHides = hides }
    }

    /// How the real Dock was when My Dock last gave its place back.
    private var lastBefore: RealHiding?

    /// How the real Dock is before My Dock hides it. Off and on again quickly: the real Dock is not back yet and still has
    /// My Dock's own hiding, so what was `known` counts, or its own auto-hide would be lost for good.
    static func before(_ now: RealHiding, old: Bool?, known: RealHiding?) -> RealHiding {
        var before = now
        // An older version hid it and only kept auto-hide; the wait was never changed then.
        if let old { before.autohide = old }
        // Left hidden by an earlier Dockiko that could not put it back: then "before" is the normal wait.
        return before.isForMyDock ? known ?? RealHiding(autohide: false, delay: nil) : before
    }

    private var pendingRealDock: DispatchWorkItem?
    /// What the waiting change will do; nil when nothing waits.
    private(set) var pendingWish: RealHiding?

    /// Dockiko quits. The real Dock it hid comes back as it was; the next start hides it again.
    func quitting() {
        let waiting = pendingWish
        pendingRealDock?.cancel()
        pendingRealDock = nil
        pendingWish = nil
        guard !AppInfo.isTest else { return }
        let o = settings.values.myDock
        if o.isOn && o.hidesRealDock, let before = o.realHidingBefore {
            RealDock.shared.putBack(before)
        } else if let waiting {
            // Also while the Dock restarts: after the quit nobody would ask again.
            RealDock.shared.putBack(waiting)
        }
    }

    /// A moment later, and only the last wish: a switch flipped 50 times restarts the real Dock once, not 50 times.
    /// nil: nothing (any longer) to change.
    private func changeRealDock(_ wanted: RealHiding?) {
        pendingRealDock?.cancel()
        pendingRealDock = nil
        pendingWish = wanted
        // A test copy only remembers the wish (the self-test looks at it) and never touches the real Dock.
        guard let wanted, !AppInfo.isTest else { return }
        let item = DispatchWorkItem { [weak self] in
            self?.pendingRealDock = nil
            self?.pendingWish = nil
            RealDock.shared.set(wanted)
        }
        pendingRealDock = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: item)
    }

    /// An open app that may get a tile: a real app bundle that still exists, with its own name (bundle ID).
    /// Tools without one, such as test builds, would only be nameless "exec" blocks; other copies of Dockiko
    /// (test copies) stay out too, while this Dockiko itself may show.
    static func isDockApp(path: String, id: String?, ownPath: String = Bundle.main.bundlePath, ownID: String? = Bundle.main.bundleIdentifier) -> Bool {
        guard path.hasSuffix(".app"), let id, !id.isEmpty else { return false }
        var folder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &folder), folder.boolValue else { return false }
        if id == ownID { return path == ownPath && !AppInfo.isTest }
        return true
    }

    /// The tiles: your apps and folders, then the open apps that are not in it.
    func rebuild() {
        let o = options
        var list: [DockTile] = []
        let running = OpenApps.list
        var runningPaths = Set(running.compactMap(\.path))
        #if DEBUG
        // Pictures for the GitHub page: a mark under every app, without opening them all.
        if CommandLine.arguments.contains("--all-open") { runningPaths = Set(o.entries.compactMap(\.path)) }
        #endif
        for entry in o.entries {
            if let place = entry.place {
                guard Places.isFolder(place) else { continue }
                list.append(DockTile(id: entry.id.uuidString, entry: entry, path: nil, name: entry.name))
            } else if let path = entry.path {
                guard Apps.exists(path) else { continue }
                list.append(DockTile(id: entry.id.uuidString, entry: entry, path: path, name: entry.name, isRunning: runningPaths.contains(path)))
            } else {
                list.append(DockTile(id: entry.id.uuidString, entry: entry, path: nil, name: entry.isTrash ? L("Trash") : entry.name))
            }
        }
        if o.showsRunning {
            let kept = Set(o.entries.compactMap(\.path))
            var first = true, seen = Set<String>()
            for app in running {
                // Only real apps, each once: a tool without an app bundle (like a test build) is no app of the Dock,
                // and two copies of one app would give two tiles with the same id.
                guard let path = app.path, Self.isDockApp(path: path, id: app.id),
                      !kept.contains(path), seen.insert(path).inserted else { continue }
                list.append(DockTile(id: "run:" + path, path: path, name: app.name ?? Apps.name(of: path), isRunning: true, lineBefore: first && !list.isEmpty))
                first = false
            }
        }
        if list != tiles { tiles = list; followTiles() }
        // The tile under the mouse went away (removed, or its app quit): no exit comes, so auto-hide would wait forever.
        if let hovered, !list.contains(where: { $0.id == hovered }) { self.hovered = nil }
        // Watch the apps it shows, also those inside folders, so a new icon (from Ikooniko) shows at once.
        IconWatch.shared.watch(Set(list.compactMap(\.path) + o.entries.flatMap(\.apps) + GroupIcons.shared.folders.values))
        place()
    }

    private func show() {
        if !isShown { WallpaperColour.shared.start() }
        isShown = true
        place()
    }

    /// The screens that get a My Dock: all of them, or the chosen one (the main one when it is not there).
    var screensInUse: [NSScreen] {
        options.everyScreen ? NSScreen.screens : [Self.screen(for: options.screen)].compactMap { $0 }
    }

    /// A name for a screen that stays the same; a screen without one gets its number.
    static func panelKey(_ screen: NSScreen, index: Int) -> String { screen.key.isEmpty ? "screen-\(index)" : screen.key }

    // MARK: Hiding by itself

    /// My Dock has slid away over the edge.
    @Published private(set) var tucked = false
    private var edgeWatch: Timer?
    private var mouseMoves: Any?
    private var lastMouse = NSPoint.zero
    private var stillSince: Date?
    private var leftAt: Date?
    private var lastCheck = Date()
    /// Goes up when an app opens or quits, so lists of open apps (like "Open now") look again.
    @Published private(set) var appsChanged = 0

    /// An app fills the whole screen of My Dock (full screen): My Dock then slides away by itself, like the real Dock,
    /// and comes up at the edge. Only the size of windows is looked at, never what is in them: no permission needed.
    @Published private(set) var inFullScreen = false
    var slidesAway: Bool { options.isOn && (options.autoHides || inFullScreen) }

    func lookForFullScreen() {
        let screens = screensInUse
        guard options.isOn, !screens.isEmpty else { return }
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let own = ProcessInfo.processInfo.processIdentifier
        let full = screens.contains { Self.fillsScreen($0.frame, windows: windows, own: own, notch: $0.safeAreaInsets.top) }
        guard full != inFullScreen else { return }
        inFullScreen = full
        watchEdge(slidesAway)
        if full { setTucked(true) }
    }

    /// A normal window (layer 0) of another app exactly as big as the screen, menu bar included: only full screen does that.
    /// Beside a notch, full screen starts one point below it, while a window made as big as possible starts right at it.
    static func fillsScreen(_ frame: NSRect, windows: [[String: Any]], own: Int32, mainTop: Double? = nil, notch: Double = 0) -> Bool {
        windows.contains { window in
            guard (window[kCGWindowLayer as String] as? Int) == 0, (window[kCGWindowOwnerPID as String] as? Int32) != own,
                  let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return false }
            // Window places count from the top left of the main screen, the screen frame from the bottom left.
            let top = (mainTop ?? NSScreen.screens.first?.frame.maxY ?? frame.maxY) - frame.maxY
            guard abs(rect.width - frame.width) < 1, abs(rect.minX - frame.minX) < 1, abs(rect.maxY - top - frame.height) < 1 else { return false }
            return abs(rect.minY - top) < 1 || notch > 0 && abs(rect.minY - top - notch - 1) < 0.6
        }
    }

    /// Looks where the mouse is, a few times a second, only while auto-hide is on. No permission needed.
    /// The timer only runs in the default mode: while a menu of My Dock is open it waits, so the Dock stays.
    private func watchEdge(_ on: Bool) {
        guard on else {
            stopWatchingEdge()
            setTucked(false)
            return
        }
        guard edgeWatch == nil else { return }
        leftAt = nil
        lookOften()
    }

    private func stopWatchingEdge() {
        edgeWatch?.invalidate()
        edgeWatch = nil
        if let mouseMoves { NSEvent.removeMonitor(mouseMoves) }
        mouseMoves = nil
    }

    private func lookOften() {
        stopWatchingEdge()
        stillSince = nil
        edgeWatch = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in self?.checkMouse() }
        // A little room lets macOS bundle these wakeups with others; 0.1 s at most still feels instant.
        edgeWatch?.tolerance = 0.02
    }

    /// My Dock is away and the mouse lies still: nothing can happen until the mouse moves, and macOS tells when it does.
    /// Over Dockiko's own windows it does not tell: a look every second is enough to notice that.
    private func restUntilMouseMoves() {
        stopWatchingEdge()
        mouseMoves = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]) { [weak self] _ in
            guard let self, self.isEdgeResting else { return }
            self.lookOften()
        }
        edgeWatch = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, self.mousePlace != self.lastMouse else { return }
            self.lookOften()
            self.checkMouse()
        }
        edgeWatch?.tolerance = 0.3
    }

    /// Waiting for the mouse to move, instead of looking where it is all the time.
    var isEdgeResting: Bool { mouseMoves != nil }

    /// The mouse lay still at the same place long enough to stop looking so often.
    static func mayRest(tucked: Bool, stillFor seconds: Double) -> Bool { tucked && seconds > 1 }

    private func checkMouse() {
        // The timer waited, for example while a menu of My Dock was open: start counting again, or it would
        // slide away the moment the menu closes.
        if Date().timeIntervalSince(lastCheck) > 0.3 { leftAt = nil }
        lastCheck = Date()
        guard !panels.isEmpty else { return }
        let mouse = mousePlace
        if mouse != lastMouse { (lastMouse, stillSince) = (mouse, nil) }
        // The mouse at the very edge, below the bar: the bar starts a few points above the edge, so without this
        // it would count as gone, slide away, and come up again at once, over and over.
        let atEdge = panels.values.contains { panel in
            guard let edges = panel.screen?.frame else { return false }
            return Self.isAtEdge(mouse, edge: options.edge, screen: edges, bar: panel.frame)
        }
        if tucked {
            if atEdge { return setTucked(false) }
            let since = stillSince ?? Date()
            stillSince = since
            if Self.mayRest(tucked: tucked, stillFor: Date().timeIntervalSince(since)) { restUntilMouseMoves() }
        } else if atEdge || isOverBar(mouse) || hovered != nil || moving != nil || carried != nil {
            leftAt = nil
        } else if let leftAt {
            if Date().timeIntervalSince(leftAt) > 0.6 { setTucked(true) }
        } else {
            leftAt = Date()
        }
    }

    /// The mouse is at the edge of the screen, along the bar.
    static func isAtEdge(_ mouse: NSPoint, edge: DockEdge, screen edges: NSRect, bar frame: NSRect) -> Bool {
        switch edge {
        case .bottom: return mouse.y <= max(edges.minY + 2, frame.minY) && mouse.x >= frame.minX && mouse.x <= frame.maxX
        case .left: return mouse.x <= max(edges.minX + 2, frame.minX) && mouse.y >= frame.minY && mouse.y <= frame.maxY
        case .right: return mouse.x >= min(edges.maxX - 3, frame.maxX) && mouse.y >= frame.minY && mouse.y <= frame.maxY
        }
    }

    func setTucked(_ on: Bool) {
        leftAt = nil
        guard tucked != on else { return }
        // In sight again without the mouse (another setting, say): look often again, so it also goes away again.
        if !on, isEdgeResting { lookOften() }
        if on { hovered = nil }
        // Away: clicks go through to what is behind it.
        panels.values.forEach { $0.ignoresMouseEvents = on }
        let motion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || isCalm
        withAnimation(motion ? nil : options.movement.animation(normal: on ? .easeIn(duration: 0.22) : .spring(response: 0.3, dampingFraction: 0.82))) { tucked = on }
    }

    private func hide() {
        hovered = nil
        carried = nil
        stopWatchingEdge()
        tucked = false
        isShown = false
        for panel in panels.values { close(panel) }
        panels = [:]
    }

    private func close(_ panel: DockPanel) {
        panel.orderOut(nil)
        panel.contentView = nil
    }

    static func labelFont(size: Double) -> Double { min(14, max(9, size * 0.24)) }

    /// How wide a label is: its text, at least half an icon. Measured, so the bar knows its length.
    static func labelWidth(_ text: String, size: Double) -> Double {
        let font = NSFont.systemFont(ofSize: labelFont(size: size), weight: .semibold)
        let width = (text as NSString).size(withAttributes: [.font: font]).width
        return max(size * 0.5, min(ceil(width) + 12, size * 4))
    }

    /// Length of the bar along the edge, without magnification.
    static func barLength(tiles: [DockTile], size: Double, spacing: Double = 0.18) -> Double { DockRuler(size: size, spacing: spacing).spots(tiles).length }

    /// The chosen size, or smaller so the whole bar (and a magnified icon) fits. Names have a smallest size of their
    /// own, so one step is not always enough.
    static func fitted(tiles: [DockTile], ruler: DockRuler, room: Double) -> Double {
        var ruler = ruler
        for _ in 0..<12 {
            let needed = ruler.spots(tiles).length + ruler.size * 1.4
            guard needed > room, ruler.size > 14 else { break }
            ruler.size = max(14, min(ruler.size - 1, (ruler.size * room / needed).rounded(.down)))
        }
        return ruler.size
    }

    static func fitted(tiles: [DockTile], size: Double, room: Double, spacing: Double = 0.18) -> Double {
        fitted(tiles: tiles, ruler: DockRuler(size: size, spacing: spacing), room: room)
    }

    /// The part of the screen My Dock may use. macOS sometimes keeps room for its own Dock a while after that one went
    /// away, without a word when it gives it back: My Dock then floated high above the edge. So a Dock that hides gets none.
    static func room(_ frame: NSRect, visible: NSRect, dockHides: Bool) -> NSRect {
        guard dockHides else { return visible }
        return NSRect(x: frame.minX, y: frame.minY, width: frame.width, height: visible.maxY - frame.minY)
    }

    /// At the middle of the edge, above (or next to) the real Dock when that one is visible.
    /// The chosen screen, or the main one (the one with the menu bar) when it is not chosen or not there.
    static func screen(for key: String?) -> NSScreen? {
        NSScreen.screens.first { key != nil && $0.key == key } ?? NSScreen.screens.first
    }

    /// Rounded up to a whole number of steps.
    static func stepped(_ length: Double, _ step: Double) -> Double { (length / step).rounded(.up) * step }

    /// The height of a name under an icon, when names show.
    static func nameHeight(size: Double, dots: DotStyle = .none) -> Double { min(12, max(9, size * 0.2)) + 2 + dots.nameGap(size: size) }

    /// Puts a My Dock on every screen in use, at the middle of its edge, and takes it away from screens that are
    /// no longer in use (or unplugged).
    func place() {
        guard isShown else { return }
        let o = options, screens = screensInUse
        let keyed = screens.enumerated().map { (Self.panelKey($1, index: $0), $1) }
        for (key, panel) in panels where !keyed.contains(where: { $0.0 == key }) {
            close(panel)
            panels[key] = nil
        }
        guard !keyed.isEmpty else { return }
        // One size for all, so the Docks look alike: the one that fits on the smallest screen.
        let hides = RealDock.shared.current.autohide, ruler = DockRuler(o, size: o.iconSize)
        let size = keyed.map { _, screen in
            let room = Self.room(screen.frame, visible: screen.visibleFrame, dockHides: hides)
            return Self.fitted(tiles: tiles, ruler: ruler, room: (o.edge == .bottom ? room.width : room.height) - 40)
        }.min() ?? o.iconSize
        let length = DockRuler(o, size: size).spots(tiles).length
        if size != self.size { self.size = size }
        for (key, screen) in keyed {
            let visible = Self.room(screen.frame, visible: screen.visibleFrame, dockHides: hides)
            // Room for the magnified icons and their name; that part is see-through and clicks go through it.
            // In steps: another size for the window costs a lot, and a slider would ask for one at every point it moves.
            let along = min(Self.stepped(length + size * 1.4 + 60, 120), (o.edge == .bottom ? visible.width : visible.height))
            let across = Self.stepped(size * 1.59 + 46 + (o.showsNames ? size * 0.16 + Self.nameHeight(size: size, dots: o.dots) : o.dots.room(size: size)), 24)
            var frame: NSRect
            switch o.edge {
            case .bottom: frame = NSRect(x: visible.midX - along / 2, y: visible.minY + 2, width: along, height: across)
            case .left: frame = NSRect(x: visible.minX + 2, y: visible.midY - along / 2, width: across + 60, height: along)
            case .right: frame = NSRect(x: visible.maxX - across - 62, y: visible.midY - along / 2, width: across + 60, height: along)
            }
            frame = frame.integral
            if let panel = panels[key] {
                if panel.frame != frame { panel.setFrame(frame, display: false) }
            } else {
                let panel = DockPanel()
                panel.contentView = DockRoom(PlainHosting(rootView: DockBar(dock: self, settings: settings, screen: key)), screen: key)
                panel.setFrame(frame, display: false)
                panel.ignoresMouseEvents = tucked
                panels[key] = panel
                panel.orderFrontRegardless()
                panel.wakeGlass()
            }
        }
    }

    /// The Dock of macOS came back or went away: macOS tells the new room a moment later, or not at all.
    func placeSoon() {
        for wait in [0.0, 0.5, 1.5, 4] { DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in self?.place() } }
    }

    // MARK: The mouse

    /// The mouse is somewhere in the window of My Dock.
    func mouse(at point: NSPoint, in room: NSSize, screen: String) {
        #if DEBUG
        if pinsHover { return }
        #endif
        guard !tucked else { return }
        if carried != nil {
            // It moves with the button up: the end of the drag never came.
            if NSEvent.pressedMouseButtons & 1 == 0 { cancelDrag() }
            return
        }
        let ruler = DockRuler(options, size: size), (along, across) = spot(at: point, in: room)
        let found = ruler.tile(along: along, across: across, in: tiles, holds: hovered != nil && hoverScreen == screen)
        guard let found else { return mouseLeft(screen) }
        if hoverScreen != screen { hoverScreen = screen }
        guard hovered != found else { return }
        hovered = found
        // Ready before the right-click: the recent files of this app.
        if let path = tiles.first(where: { $0.id == found })?.path { RecentFiles.shared.refresh(path) }
    }

    /// A place in the window of My Dock, counted along the bar at rest and from its side at the edge of the screen.
    func spot(at point: NSPoint, in room: NSSize) -> (along: Double, across: Double) {
        let edge = options.edge, half = DockRuler(options, size: size).spots(tiles).length / 2
        // The bar is 4 points from the edge of its window; from the top at the left and right.
        return (edge == .bottom ? point.x - room.width / 2 + half : room.height / 2 - point.y + half,
                (edge == .bottom ? point.y : edge == .left ? point.x : room.width - point.x) - 4)
    }

    /// How big the window of My Dock on a screen is.
    func room(of screen: String) -> NSSize? { panels[screen]?.contentView?.bounds.size }

    func mouseLeft(_ screen: String) { if hovered != nil, hoverScreen == screen { hovered = nil } }

    /// Where the bar itself is on the screen: its window is bigger, with room for icons that grow and their names.
    static func bar(in window: NSRect, edge: DockEdge, length: Double, thickness: Double) -> NSRect {
        switch edge {
        case .bottom: return NSRect(x: window.midX - length / 2, y: window.minY, width: length, height: thickness + 4)
        case .left: return NSRect(x: window.minX, y: window.midY - length / 2, width: thickness + 4, height: length)
        case .right: return NSRect(x: window.maxX - thickness - 4, y: window.midY - length / 2, width: thickness + 4, height: length)
        }
    }

    /// The mouse is over a bar, or over an icon that sticks out of it.
    private func isOverBar(_ mouse: NSPoint) -> Bool {
        let ruler = DockRuler(options, size: size), length = ruler.spots(tiles).length, extra = hovered == nil ? 0 : size * 0.55
        return panels.values.contains {
            Self.bar(in: $0.frame, edge: options.edge, length: length + extra * 2, thickness: ruler.thickness + extra).insetBy(dx: -6, dy: -6).contains(mouse)
        }
    }

    // MARK: Clicking

    func click(_ tile: DockTile, from view: NSView? = nil) {
        // The end of a drag is not a click.
        guard carried == nil else { return }
        if tile.entry?.isTrash == true {
            Trash.open()
            return
        }
        if let place = tile.entry?.place {
            Places.showMenu(place)
            return
        }
        if let entry = tile.entry, entry.isFolder {
            showFolder(entry)
            return
        }
        guard let path = tile.path else { return }
        if !tile.isRunning { play(options.openEffect, on: tile.id) }
        Apps.open(path)
    }

    /// Plays an open effect on one icon, step by step. A new one stops the one before.
    func play(_ effect: OpenEffect, on id: String) {
        if effect.moves && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { return }
        if isCalm { return }
        let steps = effect.steps, rest = TileMotion()
        guard !steps.isEmpty else { return }
        motionTurn += 1
        let turn = motionTurn
        motion = rest
        moving = id
        func step(_ index: Int) {
            guard turn == motionTurn else { return }
            guard index < steps.count else { moving = nil; return }
            let (target, animation, duration) = steps[index]
            withAnimation(animation) { motion = target }
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) { step(index + 1) }
        }
        step(0)
    }

    /// The apps of a folder as a menu, at the mouse.
    func showFolder(_ entry: DockEntry) {
        let menu = NSMenu()
        let apps = entry.apps.filter(Apps.exists)
        if apps.isEmpty {
            let item = NSMenuItem(title: L("This folder is empty. Add apps in Dockiko."), action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        for path in apps {
            let item = MenuAction.item(Apps.name(of: path)) { Apps.open(path) }
            let icon = Apps.icon(path).copy() as? NSImage
            icon?.size = NSSize(width: 20, height: 20)
            item.image = icon
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(MenuAction.item(L("Change folder…")) { AppDelegate.shared?.openWindow(tab: .myDock); ViewState.shared.show(.myDock, .apps) })
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    func keep(_ path: String) {
        settings.change { prefs in
            guard !prefs.myDock.entries.contains(where: { $0.path == path }), prefs.myDock.entries.count < MyDockSettings.maxEntries else { return }
            prefs.myDock.add(.app(path))
        }
    }

    /// Auto-hide on or off. A real Dock that also hides at this edge would come up together with My Dock:
    /// it stays away then.
    func setAutoHides(_ on: Bool) {
        let my = options, real = RealDock.shared
        let both = on && my.isOn && !my.hidesRealDock && real.current.autohide && real.current.edge == my.edge
        settings.change { $0.myDock.autoHides = on; if both { $0.myDock.hidesRealDock = true } }
        if both { ViewState.shared.message = L("The Dock of macOS now stays away too, or both would come up at the edge together. Press ⌥⌘D to show it.") }
    }

    /// Adds room between apps at the end; drag it to its place on the page My Dock.
    func addSpace(_ kind: SpaceKind, name: String = "") {
        settings.change { prefs in
            guard prefs.myDock.entries.count < MyDockSettings.maxEntries else { return }
            prefs.myDock.add(.spacer(kind, String(name.prefix(30))))
        }
    }

    /// The last thing removed from My Dock, so one click puts it back (a folder with apps is gone in one click).
    struct Removed: Equatable { let entry: DockEntry; let index: Int }
    @Published private(set) var lastRemoved: Removed?
    /// My Dock as it was before "Tidy up", to put back with one click (only in the same profile).
    @Published var beforeTidy: [DockEntry]?
    /// What "Tidy up" made: once My Dock changes after that, putting back would undo that change too, so it is no longer offered.
    var tidiedTo: [DockEntry]?
    var canUndoTidy: Bool { beforeTidy != nil && options.entries == tidiedTo }

    func remove(_ id: UUID) {
        settings.change { prefs in
            guard let index = prefs.myDock.entries.firstIndex(where: { $0.id == id }) else { return }
            lastRemoved = Removed(entry: prefs.myDock.entries[index], index: index)
            prefs.myDock.entries.remove(at: index)
        }
    }

    /// An app dragged on a group: into the group, and out of the bar. "Put back" in the menu brings it back in the bar.
    func putInto(_ group: String, _ tile: DockTile) -> Bool {
        let entries = options.entries
        guard let path = tile.path, let folder = entries.first(where: { $0.isFolder && $0.id.uuidString == group }),
              folder.apps.contains(path) || folder.apps.count < 200 else { return false }
        settings.change { prefs in
            if let index = prefs.myDock.entries.firstIndex(where: { $0.id == folder.id }), !prefs.myDock.entries[index].apps.contains(path) { prefs.myDock.entries[index].apps.append(path) }
            prefs.myDock.entries.removeAll { $0.id == tile.entry?.id }
        }
        if let entry = tile.entry, let index = entries.firstIndex(where: { $0.id == entry.id }) { lastRemoved = Removed(entry: entry, index: index) }
        rebuild()
        return true
    }

    /// Another profile: what was removed belongs to the one before, so it is not offered here.
    func forgetRemovedOnSwitch() {
        let active = settings.values.activeProfile
        if active != profileSeen { lastRemoved = nil; beforeTidy = nil }
        profileSeen = active
    }

    /// Puts the last removed app or folder back where it was.
    func undoRemove() {
        forgetRemovedOnSwitch()
        guard let removed = lastRemoved else { return }
        lastRemoved = nil
        settings.change { prefs in
            let entries = prefs.myDock.entries
            guard !entries.contains(where: { $0.id == removed.entry.id || ($0.path != nil && $0.path == removed.entry.path) }),
                  entries.count < MyDockSettings.maxEntries else { return }
            prefs.myDock.entries.insert(removed.entry, at: min(removed.index, entries.count))
        }
    }

    /// Apps dropped on a folder go into that folder; anything else is not for a folder of apps.
    func drop(_ urls: [URL], into folder: UUID) {
        let apps = urls.filter { $0.pathExtension == "app" }.map(\.path)
        guard !apps.isEmpty else { return }
        settings.change { prefs in
            guard let index = prefs.myDock.entries.firstIndex(where: { $0.id == folder && $0.isFolder }) else { return }
            for path in apps where !prefs.myDock.entries[index].apps.contains(path) && prefs.myDock.entries[index].apps.count < 200 {
                prefs.myDock.entries[index].apps.append(path)
            }
        }
    }

    /// Files dropped on an app: that app opens them, as in the real Dock. Apps dropped on an app are kept instead.
    func drop(_ urls: [URL], on path: String) {
        let apps = urls.filter { $0.pathExtension == "app" }
        let files = urls.filter { $0.pathExtension != "app" && $0.isFileURL }
        if !apps.isEmpty && !isLocked { add(apps) }
        guard !files.isEmpty else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open(Array(files.prefix(50)), withApplicationAt: URL(fileURLWithPath: path), configuration: config) { _, error in
            if error != nil { DispatchQueue.main.async { NSSound.beep() } }
        }
    }

    /// Apps dropped on the bar or chosen in the window.
    func add(_ urls: [URL]) {
        let apps = urls.filter { $0.pathExtension == "app" }.map(\.path)
        // A folder dropped on My Dock becomes a favourite folder.
        let folders = urls.filter { $0.pathExtension != "app" }.compactMap { Places.clean($0.path) }.filter(Places.isFolder)
        guard !apps.isEmpty || !folders.isEmpty else { return }
        settings.change { prefs in
            for path in apps where !prefs.myDock.entries.contains(where: { $0.path == path }) && prefs.myDock.entries.count < MyDockSettings.maxEntries {
                prefs.myDock.add(.app(path))
            }
            for folder in folders where !prefs.myDock.entries.contains(where: { $0.place == folder }) && prefs.myDock.entries.count < MyDockSettings.maxEntries {
                prefs.myDock.add(.place(folder))
            }
        }
    }

    /// The Trash, at the end; there is only one.
    func addTrash() {
        settings.change { prefs in
            guard !prefs.myDock.entries.contains(where: \.isTrash), prefs.myDock.entries.count < MyDockSettings.maxEntries else { return }
            prefs.myDock.entries.append(.trash)
        }
    }
}

/// A menu item that runs a closure.
final class MenuAction: NSObject {
    private let action: () -> Void
    private init(_ action: @escaping () -> Void) { self.action = action }
    @objc private func run() { action() }

    static func item(_ title: String, _ action: @escaping () -> Void) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(run), keyEquivalent: "")
        let target = MenuAction(action)
        item.target = target
        item.representedObject = target
        return item
    }
}

// MARK: - The bar

struct DockBar: View {
    @ObservedObject var dock: MyDock
    @ObservedObject var settings: AppSettings
    /// The screen this My Dock is on.
    var screen = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let o = settings.values.myDock, size = dock.size
        let vertical = o.edge != .bottom
        let dark = DockBackground.isDark(o.theme)
        let alignment: Alignment = o.edge == .bottom ? .bottom : o.edge == .left ? .leading : .trailing
        let names = o.showsNames ? MyDock.nameHeight(size: size, dots: o.dots) : 0
        // At the edge of the screen the mark needs its room; with names it sits between icon and name.
        let outside = o.showsNames ? size * 0.16 : o.dots.room(size: size)
        // How wide one tile is with its name; at the left or right the bar is that wide, at the bottom that much higher.
        let column = o.showsNames ? size * (1 + o.spacing) - 2 : size
        let thickness = DockRuler(o, size: size).thickness
        let tiles = dock.carried?.order ?? dock.tiles, still = reduceMotion || settings.values.calm
        let content = Group {
            ForEach(Array(tiles.enumerated()), id: \.element.id) { index, tile in
                if tile.lineBefore {
                    Rectangle().fill((dark ? Color.white : Color.black).opacity(0.25))
                        .frame(width: vertical ? size * 0.7 : 1.5, height: vertical ? 1.5 : size * 0.7)
                        // Level with the icons, not with the names below them.
                        .padding(.bottom, vertical ? 0 : names + size * 0.15)
                        .padding(o.edge == .right ? .trailing : .leading, vertical ? (column - size * 0.7) / 2 : 0)
                }
                if let kind = tile.entry?.space {
                    SpaceView(dock: dock, settings: settings, tile: tile, kind: kind, size: size, vertical: vertical, dark: dark, column: column)
                        .padding(.bottom, vertical ? 0 : names)
                } else {
                    let pose = pose(index)
                    TileView(dock: dock, tile: tile, size: size, scale: pose.scale, edge: o.edge, dark: dark, dots: o.dots,
                             names: o.showsNames ? column : nil, screen: screen, hover: pose.motion, accent: Color(hex: o.accent))
                        // Its place stays open, the icon itself is with the mouse.
                        .opacity(dock.carried?.id == tile.id ? 0 : 1)
                        // The group under the dragged app: let go and it goes in there.
                        .scaleEffect(dock.carried?.group == tile.id ? 1.18 : 1, anchor: o.edge == .bottom ? .bottom : o.edge == .left ? .leading : .trailing)
                        .animation(still ? nil : .spring(response: 0.22, dampingFraction: 0.7), value: dock.carried?.group)
                }
            }
        }
        let bar = Group {
            if vertical { VStack(alignment: o.edge == .left ? .leading : .trailing, spacing: size * o.spacing) { content } }
            else { HStack(alignment: .bottom, spacing: size * o.spacing) { content } }
        }
        .padding(vertical ? .vertical : .horizontal, size * 0.25)
        .padding(o.edge == .bottom ? .bottom : o.edge == .left ? .leading : .trailing, outside)
        .background(alignment: alignment) {
            MyDockBackground(my: o, corner: min(size * 0.38 * o.roundness, thickness / 2), calm: settings.values.calm)
                .frame(width: vertical ? thickness : nil, height: vertical ? nil : thickness)
                .contentShape(Rectangle())
                // Right-click on the bar itself, between the icons.
                .contextMenu { DockMenu(settings: settings) }
        }
        .animation(still ? nil : o.movement.animation(normal: .spring(response: 0.25, dampingFraction: 0.75)), value: dock.hovered)
        .animation(still || dock.carried == nil ? nil : .spring(response: 0.25, dampingFraction: 0.85), value: tiles.map(\.id))
        .simultaneousGesture(DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { dock.drag(from: $0.startLocation, to: $0.location, screen: screen) }
            .onEnded { _ in dock.endDrag() })
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            guard !settings.values.dockLocked else { return false }
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { dock.add([url]) } }
                }
            }
            return true
        }
        // Auto-hide: the whole bar slides out over its edge.
        let away = dock.tucked ? size * 2 + 80 + names : 0
        bar.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .padding(o.edge == .bottom ? .bottom : o.edge == .left ? .leading : .trailing, 4)
            .offset(x: o.edge == .left ? -away : o.edge == .right ? away : 0, y: o.edge == .bottom ? away : 0)
            .overlay {
                if let carried = dock.carried, carried.screen == screen, let tile = tiles.first(where: { $0.id == carried.id }), tile.entry?.space == nil {
                    CarriedIcon(dock: dock, tile: tile, lands: carried.lands, goesIn: carried.group != nil, dark: dark, calm: still, carry: dock.carry)
                }
            }
    }

    /// Bigger near the mouse like the real Dock, or another effect; only on the screen where the mouse is.
    /// Calm mode keeps only the effects that do not move: bigger and light up.
    private func pose(_ index: Int) -> (scale: Double, motion: TileMotion) {
        let my = settings.values.myDock
        guard my.magnifies, dock.hoverScreen == screen, let hovered = dock.hovered,
              let at = dock.tiles.firstIndex(where: { $0.id == hovered }) else { return (1, TileMotion()) }
        let effect = (settings.values.calm || reduceMotion) && my.hover != .glow ? HoverEffect.magnify : my.hover
        return effect.pose(distance: Double(abs(index - at)))
    }
}

/// Room between apps: empty, or a thin line. Right-click removes it.
struct SpaceView: View {
    @ObservedObject var dock: MyDock
    @ObservedObject var settings: AppSettings
    let tile: DockTile
    let kind: SpaceKind
    let size: Double
    let vertical: Bool
    let dark: Bool
    /// How wide the tiles are at the left or right, so a space sits in the middle like the icons.
    var column: Double?

    var body: some View {
        let along = DockRuler(size: size).length(of: tile)
        let across = column ?? size
        Group {
            if kind == .label {
                Text(tile.entry?.name ?? "").font(.system(size: MyDock.labelFont(size: size), weight: .semibold)).lineLimit(1).truncationMode(.tail)
                    .foregroundColor(dark ? .white.opacity(0.85) : .black.opacity(0.7))
                    .rotationEffect(.degrees(vertical ? -90 : 0))
                    .fixedSize()
                    .frame(width: vertical ? across : along, height: vertical ? along : size)
            } else if kind == .line {
                Rectangle().fill((dark ? Color.white : Color.black).opacity(0.3))
                    .frame(width: vertical ? size * 0.7 : along, height: vertical ? along : size * 0.7)
                    .frame(width: vertical ? across : along, height: vertical ? along : size)
            } else {
                Color.clear.frame(width: vertical ? across : along, height: vertical ? along : size)
            }
        }
        .contentShape(Rectangle())
        .contextMenu {
            if let entry = tile.entry, !dock.isLocked { Button(L("Remove from My Dock")) { dock.remove(entry.id) } }
            Divider()
            DockMenu(settings: settings)
        }
        .accessibilityElement()
        .accessibilityLabel(tile.entry?.title ?? kind.title)
    }
}

struct TileView: View {
    @ObservedObject var dock: MyDock
    /// The number of things in the Trash is part of its name.
    @ObservedObject private var trash = TrashState.shared
    let tile: DockTile
    let size: Double
    let scale: Double
    let edge: DockEdge
    let dark: Bool
    var dots = DotStyle.dot
    /// The width of the name under the icon; nil: names show only under the mouse.
    var names: Double?
    var screen = ""
    /// What the mouse over it (or near it) does: up, turned, bigger or a light.
    var hover = TileMotion()
    /// The colour of the theme, for the marks under open apps.
    var accent = Color.orange

    var body: some View {
        let side = size * scale, hovered = dock.hovered == tile.id && dock.hoverScreen == screen
        let played = dock.moving == tile.id ? dock.motion : TileMotion()
        let motion = TileMotion(lift: played.lift + hover.lift, scale: played.scale * hover.scale, angle: played.angle + hover.angle,
                                glow: max(played.glow, hover.glow))
        let lift = size * motion.lift
        let rise = max(0, lift + size * (motion.scale - 1))
        let offset: CGSize = edge == .bottom ? CGSize(width: 0, height: -lift) : CGSize(width: edge == .left ? lift : -lift, height: 0)
        let core = icon(side)
            .frame(width: side, height: side)
            .shadow(color: Color(hex: 0xFFD36A).opacity(motion.glow), radius: size * 0.2 * motion.glow)
            .shadow(color: Color(hex: 0xFF9A3D).opacity(motion.glow * 0.8), radius: size * 0.45 * motion.glow)
            .scaleEffect(motion.scale, anchor: edge == .bottom ? .bottom : edge == .left ? .leading : .trailing)
            .rotationEffect(.degrees(motion.angle))
            .offset(offset)
            .overlay(alignment: edge == .bottom ? .bottom : edge == .left ? .leading : .trailing) {
                if tile.isRunning {
                    // With names under the icons, the mark sits in the room between icon and name.
                    // Its middle is placed, not its edge: every mark, big or small, sits in the middle of the room it has.
                    let away = dots.middle(size: size, names: names != nil)
                    RunningMark(style: dots, size: size, edge: edge, dark: dark, accent: accent)
                        .fixedSize().frame(width: 0, height: 0)
                        .offset(x: edge == .left ? -away : edge == .right ? away : 0, y: edge == .bottom || names != nil ? away : 0)
                }
            }
        Group {
            if let names {
                VStack(spacing: dots.nameGap(size: size)) {
                    core
                    Text(tile.name).font(.system(size: min(12, max(9, size * 0.2)), weight: .medium)).lineLimit(1).truncationMode(.middle)
                        .foregroundColor(dark ? .white : .black.opacity(0.8))
                        .frame(width: names)
                        .allowsHitTesting(false)
                }
            } else {
                core
            }
        }
            .overlay(alignment: edge == .bottom ? .top : edge == .left ? .trailing : .leading) {
                if hovered && names == nil {
                    Text(fullName).font(.system(size: 12, weight: .medium)).lineLimit(1).fixedSize()
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Capsule().fill(.black.opacity(0.72)))
                        .foregroundColor(.white)
                        // The name moves along when the icon rises or grows under the mouse, so it never covers it.
                        .offset(x: edge == .left ? rise : edge == .right ? -rise : 0, y: edge == .bottom ? -30 - rise : 0)
                        .alignmentGuide(edge == .left ? .trailing : .leading) { d in edge == .left ? d[.leading] - 10 : d[.trailing] + 10 }
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { dock.click(tile) }
            .onDrop(of: [.fileURL], isTargeted: Binding(get: { dock.hovered == tile.id }, set: { inside in
                if inside { dock.hoverScreen = screen; dock.hovered = tile.id } else if dock.hovered == tile.id { dock.hovered = nil }
            })) { providers in
                if tile.entry?.isTrash == true {
                    Self.urls(from: providers) { Trash.throwAway($0) }
                } else if tile.entry?.place != nil {
                    return false
                } else if let path = tile.path {
                    Self.urls(from: providers) { dock.drop($0, on: path) }
                } else if let folder = tile.entry?.id, !dock.isLocked {
                    Self.urls(from: providers) { dock.drop($0, into: folder) }
                }
                return true
            }
            .contextMenu { TileMenu(dock: dock, tile: tile) }
            .accessibilityElement()
            .accessibilityLabel(fullName)
            .accessibilityAddTraits(.isButton)
    }

    /// With the number of things in it, for the Trash.
    private var fullName: String {
        tile.entry?.isTrash == true && AppSettings.shared.values.myDock.showsTrashLevel ? trash.title : tile.name
    }

    /// The files of a drop, all at once, on the main thread.
    static func urls(from providers: [NSItemProvider], done: @escaping ([URL]) -> Void) {
        let group = DispatchGroup()
        var urls: [URL] = []
        let lock = NSLock()
        for provider in providers.prefix(50) {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { lock.lock(); urls.append(url); lock.unlock() }
                group.leave()
            }
        }
        group.notify(queue: .main) { done(urls) }
    }

    @ViewBuilder func icon(_ side: Double) -> some View {
        if tile.entry?.isTrash == true {
            TrashIcon()
        } else if let place = tile.entry?.place {
            AppIcon(path: place)
        } else if let path = tile.path {
            AppIcon(path: path)
        } else if let entry = tile.entry {
            FolderIcon(entry: entry, side: side, dark: dark)
        }
    }

}

/// The right-click menu of an icon. A view of its own, so it is only made when the menu opens: it asks macOS
/// about open apps, Ikooniko and recent files, which is too slow for every picture of a moving icon.
struct TileMenu: View {
    let dock: MyDock
    let tile: DockTile

    var body: some View {
        if let path = tile.path {
            Button(L("Open")) { Apps.open(path) }
            let recent = RecentFiles.shared.files(for: path)
            if !recent.isEmpty {
                Menu(L("Recent files")) {
                    ForEach(recent, id: \.self) { url in
                        Button(FileManager.default.displayName(atPath: url.path)) { dock.drop([url], on: path) }
                    }
                }
            }
            Button(L("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
            if IkoonikoLink.isInstalled, IkoonikoLink.canChange(path) {
                Button(L("Another icon in Ikooniko…")) { IkoonikoLink.shared.changeIcon(of: path) }
            }
            if !dock.isLocked {
                if let entry = tile.entry { Button(L("Remove from My Dock")) { dock.remove(entry.id) } }
                else { Button(L("Keep in My Dock")) { dock.keep(path) } }
            }
            if tile.isRunning, let app = OpenApps.list.first(where: { $0.path == path })?.app {
                Divider()
                Button(L("Quit")) { app.terminate() }
            }
        } else if let entry = tile.entry, entry.isTrash {
            Button(L("Open")) { Trash.open() }
            Button(L("Empty Trash…")) { Trash.askToEmpty() }
            if !dock.isLocked { Button(L("Remove from My Dock")) { dock.remove(entry.id) } }
        } else if let place = tile.entry?.place, let entry = tile.entry {
            Button(L("Open in Finder")) { NSWorkspace.shared.open(URL(fileURLWithPath: place)) }
            if !dock.isLocked { Button(L("Remove from My Dock")) { dock.remove(entry.id) } }
        } else if let entry = tile.entry {
            Button(L("Open folder")) { dock.showFolder(entry) }
            if IkoonikoLink.isInstalled { Button(L("Make an icon in Ikooniko…")) { IkoonikoLink.shared.changeIcon(ofGroup: entry.id) } }
            if !dock.isLocked { Button(L("Remove from My Dock")) { dock.remove(entry.id) } }
        }
        // Only what is about this icon. Everything about My Dock itself is in the menu of the bar.
        Divider()
        DockSettingsButton()
    }
}

/// A folder: its own icon when it has one, otherwise a soft square with the first four apps in it.
struct FolderIcon: View {
    let entry: DockEntry
    let side: Double
    let dark: Bool
    @ObservedObject private var own = GroupIcons.shared

    var body: some View {
        if let folder = own.icons[entry.id] { AppIcon(path: folder) } else { apps }
    }

    private var apps: some View {
        let apps = Array(entry.apps.filter(Apps.exists).prefix(4))
        return RoundedRectangle(cornerRadius: side * 0.24, style: .continuous)
            .fill((dark ? Color.white : Color.white).opacity(dark ? 0.16 : 0.42))
            .overlay(RoundedRectangle(cornerRadius: side * 0.24, style: .continuous).strokeBorder(.white.opacity(0.5), lineWidth: 1))
            .overlay {
                if apps.isEmpty {
                    Image(systemName: "folder.fill").font(.system(size: side * 0.42)).foregroundColor(.white.opacity(0.9))
                } else {
                    // A plain grid of at most four: a lazy grid in a small tile drew only the first app.
                    VStack(spacing: side * 0.06) {
                        ForEach(0..<(apps.count + 1) / 2, id: \.self) { row in
                            HStack(spacing: side * 0.06) {
                                ForEach(apps[(row * 2)..<min(row * 2 + 2, apps.count)], id: \.self) { path in
                                    AppIcon(path: path).frame(width: side * 0.34, height: side * 0.34)
                                }
                            }
                            .frame(width: side * 0.74, alignment: .leading)
                        }
                    }
                }
            }
            .padding(side * 0.06)
    }
}
