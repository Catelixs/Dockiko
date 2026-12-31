#if DEBUG
import AppKit

/// `Dockiko --stress-test` (debug builds only, with DOCKIKO_HOME): does what an impatient person does, very fast,
/// with the real windows, and measures the memory before and after. Never touches the real Dock (a test copy cannot).
enum StressTest {
    static func memory() -> Int {
        // The number Activity Monitor shows: the resident size also counts pages macOS can take back.
        var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
        return result == KERN_SUCCESS ? Int(info.phys_footprint) / 1_048_576 : 0
    }

    /// `--find-test`: goes to every place of "Search the settings" in the real window, and looks whether something lights up.
    static func findEverything() {
        guard AppInfo.isTest else { print("find test needs DOCKIKO_HOME"); exit(2) }
        AppSettings.shared.change { $0.knowsBasics = true }
        AppDelegate.shared?.openWindow(tab: .settings)
        let places = SettingsPlace.all
        var dark: [String] = []
        func next(_ n: Int) {
            guard n < places.count else {
                clickTheDock()
                print("found \(places.count - dark.count) of \(places.count), nothing lit up for: \(dark)")
                exit(dark.isEmpty ? 0 : 1)
            }
            let place = places[n]
            Found.shared.seen = []
            ViewState.shared.show(place)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                let lit = place.id == "profiles" ? ViewState.shared.showsProfiles : !Found.shared.seen.isEmpty
                ViewState.shared.showsProfiles = false
                if !lit { dark.append(place.id) }
                next(n + 1)
            }
        }
        next(0)
    }

    /// A click made inside the program itself (never the real mouse) on the Dock at the top of the window.
    private static func clickTheDock() {
        let state = ViewState.shared, settings = AppSettings.shared
        state.show(.myDock, .apps)
        guard let window = NSApp.windows.first(where: { $0.title == "Dockiko" }) else { return }
        window.setContentSize(NSSize(width: 920, height: 680))
        func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        func click(_ x: Double, fromTop y: Double) -> AppSection {
            wait(0.5)
            let at = NSPoint(x: x, y: window.frame.height - y)
            // Straight to the view: a window that is not in front keeps the first click to itself.
            let view = window.contentView?.hitTest(at)
            if let button = view as? NSButton { button.performClick(nil); wait(0.4); return state.section }
            for (kind, send) in [(NSEvent.EventType.leftMouseDown, { view?.mouseDown(with: $0) }), (.leftMouseUp, { view?.mouseUp(with: $0) })] as [(NSEvent.EventType, (NSEvent) -> Void)] {
                if let event = NSEvent.mouseEvent(with: kind, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { send(event) }
            }
            wait(0.4)
            return state.section
        }
        settings.change { $0.myDock.entries = [.app("/System/Applications/Mail.app")]; $0.myDock.iconSize = 48 }
        print("click on an icon: \(click(553, fromTop: 130)), on the bar beside it: \(click(553 + 21, fromTop: 130))")
        let paths = ["Mail", "Notes", "Maps", "Music", "Home"].map { "/System/Applications/\($0).app" }
        settings.change { $0.myDock.entries = paths.map(DockEntry.app) }
        wait(0.6)
        let side = min(48 * 0.72, 128), spots = DockRow.spots(settings.values.myDock.entries, side: side, spacing: settings.values.myDock.spacing)
        func x(_ n: Int) -> Double { 553 - spots.length / 2 + (spots.tiles[n].lowerBound + spots.tiles[n].upperBound) / 2 }
        func order() -> String { settings.values.myDock.entries.map(\.name).joined(separator: " ") }
        /// Drags inside the program itself, step by step, `up` points higher at the end.
        func drag(_ from: Int, to: Int, up: Double = 0) {
            let start = NSPoint(x: x(from), y: window.frame.height - 130), view = window.contentView?.hitTest(start)
            func send(_ kind: NSEvent.EventType, _ at: NSPoint, _ body: (NSEvent) -> Void) {
                if let event = NSEvent.mouseEvent(with: kind, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { body(event) }
                wait(0.03)
            }
            send(.leftMouseDown, start) { view?.mouseDown(with: $0) }
            let end = NSPoint(x: x(to), y: start.y + up)
            for n in 1...12 { send(.leftMouseDragged, NSPoint(x: start.x + (end.x - start.x) * Double(n) / 12, y: start.y + up * Double(n) / 12)) { view?.mouseDragged(with: $0) } }
            send(.leftMouseUp, end) { view?.mouseUp(with: $0) }
            wait(0.4)
        }
        print("before: \(order())")
        drag(0, to: 3); print("first to the fourth place: \(order())")
        drag(4, to: 0); print("last to the first place: \(order())")
        let was = order()
        drag(1, to: 4, up: -300); print("dropped far away: \(order() == was ? "stays" : "MOVED: " + order())")
        state.undo(); state.undo(); print("undone twice: \(order())")
        // The small mark under a slider puts it back to normal, and only the mark does.
        state.show(.myDock, .icons)
        settings.change { $0.myDock.iconSize = 90 }
        _ = click(547, fromTop: 328); let beside = settings.values.myDock.iconSize
        _ = click(547, fromTop: 317)
        print("the mark under the slider: 90 → \(settings.values.myDock.iconSize), a click below it: \(beside)")
        state.show(.myDock, .apps); wait(0.4)
        let theme = settings.values.myDock.theme
        settings.change { $0.myDock.theme = theme == .night ? .sun : .night }
        _ = click(262, fromTop: 84)
        print("click on Undo: \(settings.values.myDock.theme == theme ? "undone" : "NOTHING HAPPENED: \(settings.canUndo) \(String(describing: window.contentView?.hitTest(NSPoint(x: 262, y: window.frame.height - 84))))")")
    }

    /// `--mouse-test`: moves of the mouse made inside the program (never the real one) along My Dock, at every side.
    static func mouse() {
        guard AppInfo.isTest else { print("mouse test needs DOCKIKO_HOME"); exit(2) }
        let dock = MyDock.shared, settings = AppSettings.shared
        dock.testMouse = NSPoint(x: -5000, y: -5000)
        settings.change { $0.myDock.isOn = true }
        func wait(_ seconds: Double) { let end = Date().addingTimeInterval(seconds); while Date() < end { if let e = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(e) } } }
        for edge in DockEdge.allCases {
            settings.change { $0.myDock.edge = edge }
            wait(1)
            guard let panel = NSApp.windows.first(where: { $0 is DockPanel && $0.isVisible }) else { continue }
            let long = edge == .bottom ? panel.frame.width : panel.frame.height, half = DockRuler(settings.values.myDock, size: dock.size).spots(dock.tiles).length / 2
            var seen: [String] = [], gone = 0, was: String?
            // Sliding away by itself: away without the mouse, back at the edge, and away again after the round.
            let hides = dock.slidesAway, frame = panel.frame, all = panel.screen?.frame ?? frame
            func place(_ away: Bool) -> NSPoint {
                switch edge {
                case .bottom: return NSPoint(x: frame.midX, y: away ? frame.minY + 500 : all.minY)
                case .left: return NSPoint(x: away ? frame.minX + 500 : all.minX, y: frame.midY)
                case .right: return NSPoint(x: away ? frame.maxX - 500 : all.maxX - 1, y: frame.midY)
                }
            }
            dock.testMouse = place(true); wait(2.5)
            let awayFirst = dock.tucked
            dock.testMouse = place(false); wait(1.8)
            let came = !dock.tucked
            // Straight to the view: macOS itself only passes moves on while the real mouse is there too.
            for step in stride(from: -half + 14, through: half - 14, by: 3) {
                let along = long / 2 + step, across = 4 + dock.size * 0.6
                let at = edge == .bottom ? NSPoint(x: along, y: across) : NSPoint(x: edge == .left ? across : panel.frame.width - across, y: along)
                if let e = NSEvent.mouseEvent(with: .mouseMoved, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0) { dock.testMouse = panel.convertPoint(toScreen: at); panel.contentView?.mouseMoved(with: e) }
                wait(0.03)
                if dock.hovered == nil && was != nil { gone += 1; print("gone at \(Int(step)) of \(Int(half)), after \(was!)") }
                if let now = dock.hovered, now != seen.last { seen.append(now) }
                was = dock.hovered
            }
            dock.testMouse = place(true); wait(2.5)
            let awayAgain = dock.tucked
            print("\(edge.rawValue): \(dock.tiles.count) icons, lit up in a row: \(seen.count), all gone on the way: \(gone)" + (hides ? ", away: \(awayFirst), back at the edge: \(came), away again: \(awayAgain)" : ""))
        }
        exit(0)
    }

    /// `--carry-test`: drags icons on My Dock itself, at every side, with clicks made inside the program.
    /// With `--stay` it stops halfway through a drag at the bottom, for a picture.
    static func carry() {
        guard AppInfo.isTest else { print("carry test needs DOCKIKO_HOME"); exit(2) }
        let dock = MyDock.shared, settings = AppSettings.shared
        dock.testMouse = NSPoint(x: -5000, y: -5000)
        settings.change { $0.myDock.isOn = true }
        func wait(_ seconds: Double) { let end = Date().addingTimeInterval(seconds); while Date() < end { if let e = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(e) } } }
        var bad = 0
        func say(_ what: String, _ good: Bool) { print((good ? "ok    " : "WRONG ") + what); if !good { bad += 1 } }
        for edge in DockEdge.allCases {
            settings.change { $0.myDock.edge = edge; $0.dockLocked = false; $0.myDock.autoHides = false }
            wait(1)
            guard let panel = NSApp.windows.first(where: { $0 is DockPanel && $0.isVisible }) else { say("no My Dock", false); continue }
            /// From the middle of one tile to another place, `out` points away from the edge.
            func drag(_ from: Int, to along: Double, out: Double = 0, ends: Bool = true, half: () -> Void = {}) {
                let ruler = DockRuler(settings.values.myDock, size: dock.size), (spots, length) = ruler.spots(dock.tiles), room = panel.frame.size
                func at(_ along: Double, _ out: Double) -> NSPoint {
                    let across = 4 + ruler.iconAcross + out
                    switch edge {
                    case .bottom: return NSPoint(x: room.width / 2 - length / 2 + along, y: across)
                    case .left: return NSPoint(x: across, y: room.height / 2 + length / 2 - along)
                    case .right: return NSPoint(x: room.width - across, y: room.height / 2 + length / 2 - along)
                    }
                }
                let start = (spots[from].lowerBound + spots[from].upperBound) / 2
                func send(_ kind: NSEvent.EventType, _ point: NSPoint) {
                    if let e = NSEvent.mouseEvent(with: kind, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { panel.sendEvent(e) }
                    wait(0.02)
                }
                send(.leftMouseDown, at(start, 0))
                for n in 1...15 { send(.leftMouseDragged, at(start + (along - start) * Double(n) / 15, out * Double(n) / 15)) }
                wait(0.3)
                half()
                guard ends else { return }
                send(.leftMouseUp, at(along, out))
                wait(0.4)
            }
            func middle(_ index: Int) -> Double { let spot = DockRuler(settings.values.myDock, size: dock.size).spots(dock.tiles).tiles[index]; return (spot.lowerBound + spot.upperBound) / 2 }
            let before = dock.tiles.map(\.id), own = settings.values.myDock.entries.count, open = Set(OpenApps.list.compactMap(\.path))
            if CommandLine.arguments.contains("--stay") {
                guard edge == .bottom else { continue }
                // `--stay 3`: over the icon at place 3, for a group.
                let place = CommandLine.arguments.firstIndex(of: "--stay").flatMap { CommandLine.arguments.indices.contains($0 + 1) ? Int(CommandLine.arguments[$0 + 1]) : nil } ?? 4
                drag(1, to: middle(place), out: dock.size * 0.3, ends: false)
                print("halfway"); return
            }
            drag(1, to: middle(4)) { say("\(edge.rawValue): the others make room while you drag", dock.carried?.order.firstIndex { $0.id == before[1] } == 4 && dock.tiles.map(\.id) == before) }
            var want = before
            want.insert(want.remove(at: 1), at: 4)
            say("\(edge.rawValue): it lands there, and is saved", dock.tiles.map(\.id) == want && settings.values.myDock.entries.map(\.id.uuidString) == Array(want.prefix(own)) && dock.carried == nil)
            settings.undo(); wait(0.3)
            say("\(edge.rawValue): undo puts it back", dock.tiles.map(\.id) == before)
            drag(1, to: middle(4), out: dock.size * 4)
            say("\(edge.rawValue): let go far away, nothing changes", dock.tiles.map(\.id) == before && dock.carried == nil)
            /// The titles of the menu a right-click opens there.
            func menu(along: Double) -> [String] {
                let ruler = DockRuler(settings.values.myDock, size: dock.size), length = ruler.spots(dock.tiles).length, room = panel.frame.size, across = 4 + ruler.iconAcross
                let at = edge == .bottom ? NSPoint(x: room.width / 2 - length / 2 + along, y: across) : NSPoint(x: edge == .left ? across : room.width - across, y: room.height / 2 + length / 2 - along)
                guard let e = NSEvent.mouseEvent(with: .rightMouseDown, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return [] }
                // Asked for, never opened: an open menu waits for a real click.
                var view = panel.contentView?.hitTest(at), menu: NSMenu?
                while menu == nil, let now = view { menu = now.menu(for: e); view = now.superview }
                menu?.update()
                return menu?.items.map { $0.isSeparatorItem ? "-" : $0.title } ?? []
            }
            let ofIcon = menu(along: middle(1)), ofBar = menu(along: (middle(1) + middle(2)) / 2)
            print("      icon: \(ofIcon.joined(separator: " | "))\n      bar:  \(ofBar.joined(separator: " | "))")
            say("\(edge.rawValue): the menu of an icon is about that icon, the one of the bar about My Dock", ofIcon.contains(L("Remove from My Dock")) && !ofIcon.contains(L("Theme"))
                && ofBar.contains(L("Theme")) && !ofBar.contains(L("Remove from My Dock")) && ofIcon.last == L("Settings for My Dock…") && ofBar.last == ofIcon.last)
            settings.change { $0.dockLocked = true }
            drag(1, to: middle(4)) { say("\(edge.rawValue): locked, nothing moves", dock.carried == nil) }
            settings.change { $0.dockLocked = false }
            if let run = dock.tiles.firstIndex(where: { $0.entry == nil }) {
                let path = dock.tiles[run].path
                drag(run, to: middle(2))
                say("\(edge.rawValue): an open app put between your own stays", settings.values.myDock.entries.count == own + 1 && settings.values.myDock.entries[2].path == path)
                settings.undo(); wait(0.3)
            } else { print("      no open app behind the line") }
            // Away, up again with the mouse at the edge, and then the mouse goes far away with an icon.
            // An app of your own on a group, and undone. The open app behind the line too.
            settings.change { $0.myDock.add(.folder("Test", ["/System/Applications/Chess.app"])) }
            wait(0.4)
            if let group = dock.tiles.lastIndex(where: { $0.entry?.isFolder == true && $0.name == "Test" }), let app = dock.tiles.firstIndex(where: { $0.entry?.path != nil }) {
                let path = dock.tiles[app].path!, count = settings.values.myDock.entries.count
                func apps() -> [String] { settings.values.myDock.entries.first { $0.name == "Test" }?.apps ?? [] }
                drag(app, to: middle(group)) { say("\(edge.rawValue): the group waits for the app", dock.carried?.group == dock.tiles[group].id) }
                say("\(edge.rawValue): the app is in the group, and out of the bar", apps().contains(path) && settings.values.myDock.entries.count == count - 1 && dock.lastRemoved?.entry.path == path)
                settings.undo(); wait(0.3)
                say("\(edge.rawValue): undo takes it out again", !apps().contains(path) && dock.tiles.map(\.id).contains(before[app]))
                if let run = dock.tiles.firstIndex(where: { $0.entry == nil }) {
                    let path = dock.tiles[run].path!
                    drag(run, to: middle(group))
                    say("\(edge.rawValue): an open app can go in too", apps().contains(path) && settings.values.myDock.entries.count == count)
                    settings.undo(); wait(0.3)
                }
                settings.undo(); wait(0.3)
            } else { say("\(edge.rawValue): no group to try", false) }
            settings.change { $0.myDock.autoHides = true }
            wait(1.5)
            say("\(edge.rawValue): it hides by itself", dock.tucked)
            let all = panel.screen?.frame ?? panel.frame
            dock.testMouse = edge == .bottom ? NSPoint(x: panel.frame.midX, y: all.minY) : NSPoint(x: edge == .left ? all.minX : all.maxX - 1, y: panel.frame.midY)
            wait(1)
            dock.testMouse = NSPoint(x: -5000, y: -5000)
            drag(1, to: middle(4), out: dock.size * 4) { wait(1.5); say("\(edge.rawValue): it does not slide away while you drag", !dock.tucked && dock.carried != nil) }
            wait(1)
            say("\(edge.rawValue): and after the drag it does", dock.tucked)
            settings.change { $0.myDock.autoHides = false }
            wait(0.5)
            say("\(edge.rawValue): a drag opens nothing", Set(OpenApps.list.compactMap(\.path)).subtracting(open).isEmpty)
        }
        print(bad == 0 ? "carry test: all good" : "carry test: \(bad) WRONG")
        exit(bad == 0 ? 0 : 1)
    }

    static func run() {
        guard AppInfo.isTest else { print("stress test needs DOCKIKO_HOME"); exit(2) }
        setvbuf(stdout, nil, _IOLBF, 0)
        let settings = AppSettings.shared
        var steps: [(String, () -> Void)] = []
        func repeatStep(_ name: String, _ times: Int, _ body: @escaping (Int) -> Void) {
            for n in 0..<times { steps.append(("\(name) \(n + 1)/\(times)", { body(n) })) }
        }
        let first = memory()
        repeatStep("My Dock on and off", 50) { n in if n % 2 == 0 { MyDock.shared.turnOn() } else { settings.change { $0.myDock.isOn = false } } }
        repeatStep("hide the real Dock on and off", 50) { n in settings.change { $0.myDock.isOn = true; $0.myDock.hidesRealDock = n % 2 == 0 } }
        repeatStep("theme", 40) { n in settings.change { $0.myDock.theme = [.sun, .glass, .night, .wallpaper][n % 4] } }
        repeatStep("icon size slider", 200) { n in settings.change { $0.myDock.iconSize = 32 + Double(n % 64) } }
        repeatStep("place", 30) { n in settings.change { $0.myDock.edge = DockEdge.allCases[n % 3] } }
        repeatStep("Find match", 30) { _ in MyDock.shared.findMatch() }
        repeatStep("search open and close", 40) { n in n % 2 == 0 ? Search.shared.show() : Search.shared.hide() }
        repeatStep("typing", 60) { n in Search.shared.show(); Search.shared.query = String("saf documents 12*3".prefix(n % 18 + 1)) }
        repeatStep("window open and close", 40) { n in
            if n % 2 == 0 { AppDelegate.shared?.openWindow(tab: AppTab.allCases[n / 2 % AppTab.allCases.count]) } else { NSApp.windows.first { $0.title == "Dockiko" }?.performClose(nil) }
        }
        repeatStep("hide by itself on and off", 50) { n in settings.change { $0.myDock.isOn = true; $0.myDock.autoHides = n % 2 == 0 } }
        repeatStep("open effects", 100) { n in
            settings.change { $0.myDock.openEffect = OpenEffect.allCases[n % OpenEffect.allCases.count] }
            if let first = MyDock.shared.tiles.first(where: { $0.path != nil }) { MyDock.shared.play(settings.values.myDock.openEffect, on: first.id) }
        }
        repeatStep("slide away and back", 60) { n in MyDock.shared.setTucked(n % 2 == 0) }
        repeatStep("remove match and find it again", 20) { n in n % 2 == 0 ? MyDock.shared.removeMatch() : MyDock.shared.findMatch() }
        repeatStep("profiles: make 10, switch 100 times", 110) { n in
            settings.change { prefs in
                if n < Profiles.max { Profiles.add("P\(n)", in: &prefs); prefs.myDock.theme = [.sun, .glass, .night][n % 3] }
                else if let id = prefs.profiles.randomElement()?.id { Profiles.use(id, in: &prefs) }
            }
        }
        repeatStep("language", 20) { n in settings.change { $0.language = n % 2 == 0 ? "nl" : "en" } }
        repeatStep("remove and put back 100 times", 100) { n in
            if n % 2 == 0, let entry = settings.values.myDock.entries.first { MyDock.shared.remove(entry.id) } else { MyDock.shared.undoRemove() }
        }
        repeatStep("apps dropped on a folder 50 times", 50) { n in
            if !settings.values.myDock.entries.contains(where: \.isFolder) { settings.change { $0.myDock.entries.append(.folder("Stress")) } }
            if let folder = settings.values.myDock.entries.first(where: \.isFolder)?.id {
                MyDock.shared.drop([URL(fileURLWithPath: "/System/Applications/Chess.app"), URL(fileURLWithPath: "/System/Applications/Maps.app")], into: folder)
            }
        }
        repeatStep("look for full screen 200 times", 200) { _ in MyDock.shared.lookForFullScreen() }
        // Since 30 December: looks, marks, effects under the mouse, tidying, the Trash, folders, recent files, rules, backups.
        let big = AppInfo.home.appendingPathComponent("Big folder", isDirectory: true)
        if !FileManager.default.fileExists(atPath: big.path) {
            try? FileManager.default.createDirectory(at: big, withIntermediateDirectories: true)
            for n in 0..<1000 { FileManager.default.createFile(atPath: big.appendingPathComponent("file \(n).txt").path, contents: Data("\(n)".utf8)) }
        }
        repeatStep("ready-made looks 80 times", 80) { n in let looks = DockLook.builtIn; looks[n % looks.count].use() }
        repeatStep("marks and effects under the mouse", 100) { n in
            settings.change { $0.myDock.dots = DotStyle.allCases[n % DotStyle.allCases.count]; $0.myDock.underMouse = HoverEffect.allCases[n % HoverEffect.allCases.count] }
        }
        repeatStep("movements", 60) { n in
            settings.change { $0.myDock.movement.curve = MoveCurve.allCases[n % MoveCurve.allCases.count]; $0.myDock.movement.side = MoveSide.allCases[n % 3]; $0.myDock.movement.duration = 0.05 + Double(n % 5) / 4 }
        }
        repeatStep("mouse over the icons 300 times", 300) { n in
            let tiles = MyDock.shared.tiles
            MyDock.shared.hoverScreen = MyDock.shared.screensInUse.first.map { MyDock.panelKey($0, index: 0) } ?? ""
            MyDock.shared.hovered = tiles.isEmpty ? nil : tiles[n % tiles.count].id
        }
        repeatStep("names, calm, lock, every screen", 80) { n in
            settings.change { prefs in
                switch n % 4 {
                case 0: prefs.myDock.showsNames.toggle()
                case 1: prefs.calm.toggle()
                case 2: prefs.dockLocked.toggle()
                default: prefs.myDock.everyScreen.toggle()
                }
            }
        }
        repeatStep("save 20 own looks (12 fit)", 20) { n in settings.change { DockLook.saveCurrent("Look \(n)", in: &$0) } }
        repeatStep("Trash in and out", 40) { n in
            if n % 2 == 0 { MyDock.shared.addTrash(); MyDock.shared.addTrash() }
            else if let trash = settings.values.myDock.entries.first(where: \.isTrash) { MyDock.shared.remove(trash.id) }
        }
        repeatStep("the Trash filled and emptied", 50) { n in
            if n % 5 == 0 { TrashPicture.newMix() }
            _ = TrashPicture.image(TrashLevel.allCases[n % 5])
            if n % 10 == 0 { IconWatch.shared.changed() }
        }
        repeatStep("spaces and labels", 30) { n in MyDock.shared.addSpace(SpaceKind.allCases[n % 3], name: String(repeating: "Lang ", count: 20)) }
        repeatStep("tidy up and put back 60 times", 60) { n in
            if n % 2 == 0 {
                let ids = Set(settings.values.myDock.entries.map(\.id))
                MyDock.shared.tidy(keep: ids, order: TidyOrder.allCases[n / 2 % 3])
            } else { MyDock.shared.undoTidy() }
        }
        repeatStep("tidy window open and close", 20) { n in
            if n == 0 { AppDelegate.shared?.openWindow(tab: .myDock) }
            ViewState.shared.showsTidy = n % 2 == 0
        }
        repeatStep("favourite folder with 1000 files", 1) { _ in MyDock.shared.add([big]) }
        repeatStep("read the folder 30 times", 30) { _ in _ = Places.items(in: big.path) }
        repeatStep("recent files of 40 apps", 40) { n in
            let apps = AppIndex.read()
            if !apps.isEmpty { RecentFiles.shared.refresh(apps[n % apps.count].path) }
        }
        repeatStep("profile rules checked 100 times", 100) { n in
            settings.change { prefs in
                prefs.autoProfiles = true
                if let first = prefs.profiles.first?.id, let i = prefs.profiles.firstIndex(where: { $0.id == first }) {
                    prefs.profiles[i].rule.from = 0
                    prefs.profiles[i].rule.to = 12 * 60
                }
            }
            AutoProfiles.shared.check(now: Date().addingTimeInterval(Double(n) * 1800))
        }
        repeatStep("backups of 30 days", 30) { n in
            Backups.makeIfNeeded(from: settings.file, now: Date().addingTimeInterval(Double(n) * 86_400))
        }
        repeatStep("search the settings 100 times", 100) { n in _ = SettingsPlace.find(["prul", "golf", "hart", "", "a", String(repeating: "x", count: 500)][n % 6]) }
        repeatStep("the parts of the page My Dock 60 times", 60) { n in
            if n == 0 { AppDelegate.shared?.openWindow(tab: .myDock) }
            ViewState.shared.show(.myDock, AppTab.myDock.sections[n % 6])
        }
        repeatStep("choices under the mouse 200 times", 200) { n in
            let hover = HoverEffect.allCases[n % HoverEffect.allCases.count], open = OpenEffect.allCases[n % OpenEffect.allCases.count]
            if n % 2 == 0 { Trying.shared.enter(.init(id: "mouse \(hover.rawValue)", text: "", show: .mouse) { $0.underMouse = hover }) }
            else { Trying.shared.enter(.init(id: "open \(open.rawValue)", text: "", show: .open) { $0.openEffect = open }) }
            if n == 199 { Trying.shared.leave(Trying.shared.offer?.id ?? "") }
        }
        // Groups have a folder on the disk: typing a name letter by letter, groups that come and go, and icons that change meanwhile.
        repeatStep("groups renamed, added and removed 300 times", 300) { n in
            settings.change { prefs in
                let groups = prefs.myDock.entries.indices.filter { prefs.myDock.entries[$0].isFolder }
                if groups.count < 20 { prefs.myDock.entries.append(.folder("G\(n)", ["/System/Applications/Chess.app"])) }
                else if n % 10 == 9 { prefs.myDock.entries.remove(at: groups[n % groups.count]) }
                else { prefs.myDock.entries[groups[n % groups.count]].name = String("Werk/thuis: \(n) é".prefix(n % 17)) }
            }
            if n % 7 == 0 { IconWatch.shared.changed() }
            if n % 50 == 0 { GroupIcons.shared.folder(of: settings.values.myDock.entries.first(where: \.isFolder)?.id ?? UUID()) { _ in } }
        }
        repeatStep("undo and redo 200 times", 200) { n in n % 5 < 3 ? settings.undo() : settings.redo() }
        repeatStep("200 apps in My Dock", 1) { _ in
            let apps = AppIndex.read().prefix(200).map(\.path)
            settings.change { $0.myDock.isOn = true; $0.myDock.entries = apps.dropLast(20).map(DockEntry.app) + (0..<20).map { .folder("Groep \($0)/x") } }
        }
        // The same steps three times: memory that keeps growing each round is a leak, one step up is a cache.
        // `DOCKIKO_STRESS_ONLY=groups`: only the steps with that word, to find out which one uses the memory.
        if let only = ProcessInfo.processInfo.environment["DOCKIKO_STRESS_ONLY"] { steps = steps.filter { $0.0.contains(only) } }
        let oneRound = steps
        steps = []
        let rounds = Int(ProcessInfo.processInfo.environment["DOCKIKO_STRESS_ROUNDS"] ?? "") ?? 3
        for round in 1...max(1, rounds) {
            steps += oneRound
            steps.append(("round \(round)", { print("after round \(round): \(memory()) MB") }))
        }
        var index = 0, spent: [String: Double] = [:], since = Date(), name = ""
        let start = Date()
        func next() {
            if !name.isEmpty { spent[name, default: 0] += Date().timeIntervalSince(since) }
            since = Date()
            name = index < steps.count ? steps[index].0.replacingOccurrences(of: #" \d+/\d+$"#, with: "", options: .regularExpression) : ""
            guard index < steps.count else {
                Search.shared.hide()
                // Let everything that was scheduled finish, then measure.
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    let last = memory()
                    print("steps: \(steps.count) in \(String(format: "%.1f", Date().timeIntervalSince(start))) s")
                    for (what, seconds) in spent.sorted(by: { $0.value > $1.value }).prefix(8) { print("  \(String(format: "%.1f", seconds)) s: \(what)") }
                    print("memory: \(first) MB → \(last) MB")
                    print("My Dock tiles: \(MyDock.shared.tiles.count), icon size: \(MyDock.shared.size)")
                    let folders = settings.values.myDock.entries.filter(\.isFolder)
                    print("folder apps never twice: \(folders.allSatisfy { Set($0.apps).count == $0.apps.count }), full screen: \(MyDock.shared.inFullScreen)")
                    print("hide the real Dock: \(settings.values.myDock.hidesRealDock), hiding before: \(String(describing: settings.values.myDock.realHidingBefore))")
                    settings.saveNow()
                    let saved = AppSettings(file: settings.file).values
                    print("saved the last values: \(saved.language == settings.values.language && saved.myDock.entries.count == settings.values.myDock.entries.count && saved.profiles == settings.values.profiles)")
                    let looks = settings.values.myLooks.count, trashes = settings.values.myDock.entries.filter(\.isTrash).count
                    print("own looks: \(looks) (at most \(DockLook.maxOwn)), Trash tiles: \(trashes), backups kept: \(Backups.list().count)")
                    let t0 = Date()
                    _ = Places.items(in: big.path)
                    print("reading a folder of 1000 files: \(Int(Date().timeIntervalSince(t0) * 1000)) ms")
                    let store = GroupFolders(root: AppInfo.home.appendingPathComponent("Groups"))
                    var seenGroups = Set<UUID>()
                    let groups = settings.values.myDock.entries.filter { $0.isFolder && seenGroups.insert($0.id).inserted }
                    let wrong = groups.filter { store.folder(of: $0.id)?.lastPathComponent != GroupFolders.safeName($0.name) }
                    print("folders of the \(groups.count) groups right on the disk: \(wrong.isEmpty)\(wrong.isEmpty ? "" : " WRONG: \(wrong.map(\.name))")")
                    print("stress test done")
                    if ProcessInfo.processInfo.environment["DOCKIKO_STRESS_STAY"] == nil { exit(0) }
                }
                return
            }
            steps[index].1()
            index += 1
            // As fast as a hand: every 15 ms.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.015, execute: next)
        }
        next()
    }
}
#endif
