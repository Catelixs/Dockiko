#if DEBUG
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// `Dockiko --self-test`: checks the parts that must never go wrong. Works in a temporary folder and a test domain,
/// so it never touches the real Dock or the real settings.
enum SelfTest {
    private static var failures = 0

    static func check(_ name: String, _ ok: Bool) {
        print(ok ? "ok    " : "FAILED", name)
        if !ok { failures += 1 }
    }

    static func run() -> Bool {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Dockiko-test-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        setenv("DOCKIKO_HOME", folder.path, 1)
        defer { try? FileManager.default.removeItem(at: folder) }

        translations()
        calmStyle()
        calculator()
        settings(folder)
        realDock(folder)
        search()
        match()
        dockFile()
        updates()
        openApps(folder)
        profiles(folder)
        iconWatch(folder)
        myDockLimits()
        customise()
        smallThings(folder)
        groupFolders(folder)
        newcomer()
        placesAndRules(folder)
        undoing()
        testerIdeas()
        dockMouse()
        stageMouse()
        breaking()
        print(failures == 0 ? "All checks passed." : "\(failures) check(s) failed.")
        return failures == 0
    }

    /// Always the same "random" numbers, so a failure comes back.
    private struct Dice: RandomNumberGenerator {
        var state: UInt64 = 20_261_230
        mutating func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state }
    }

    /// Attacks: settings files with nonsense in every place, and undo after hundreds of changes of any kind.
    private static func breaking() {
        var dice = Dice()
        var start = Preferences()
        start.myDock.entries = [.app("/System/Applications/Notes.app"), .folder("F", ["/a.app"]), .spacer(.label, "L"), .trash]
        start.myDock.match = MatchedLook(top: 1, bottom: 2, dark: true)
        start.myDock.realHidingBefore = .forMyDock
        (start.myDock.borderColour, start.myDock.glassTint, start.myDock.screen) = (5, 6, "x")
        Profiles.add("P", in: &start)
        DockLook.saveCurrent("Look", in: &start)
        let odd: [Any] = [-1, 0, 1e300, -1e300, 9_007_199_254_740_993, "", "NaN", "\u{202E}abc", String(repeating: "é", count: 5000), true, NSNull(), [], [:], [[[]]], ["a": 1], [1, "b", NSNull()], "../../etc", "/dev/zero"]
        func spoil(_ value: Any, _ chance: Int) -> Any {
            if Int.random(in: 0..<100, using: &dice) < chance { return odd.randomElement(using: &dice)! }
            if let all = value as? [String: Any] { return Dictionary(uniqueKeysWithValues: all.sorted { $0.key < $1.key }.map { ($0.key, spoil($0.value, chance)) }) }
            if let all = value as? [Any] { return all.map { spoil($0, chance) } }
            return value
        }
        let good = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(start))) as? [String: Any] ?? [:]
        var unread = 0, outside = 0, unstable = 0
        for n in 0..<3000 {
            guard var broken = spoil(good, [3, 15, 40][n % 3]) as? [String: Any] else { continue }
            if n % 7 == 0 { broken["unknown"] = odd.randomElement(using: &dice)! }
            guard let data = try? JSONSerialization.data(withJSONObject: broken), let read = try? JSONDecoder().decode(Preferences.self, from: data) else { unread += 1; continue }
            for my in [read.myDock] + read.profiles.map({ p in var m = read.myDock; p.dock.apply(to: &m); return m }) + read.myLooks.map({ l in var m = read.myDock; l.apply(to: &m); return m }) {
                let ranges = [(my.iconSize, MyDockSettings.sizes), (my.opacity, MyDockSettings.opacities), (my.roundness, MyDockSettings.roundnesses), (my.spacing, MyDockSettings.spacings),
                              (my.shadow, MyDockSettings.shadows), (my.border, MyDockSettings.borders), (my.movement.duration, Movement.durations), (my.movement.strength, Movement.strengths)]
                if ranges.contains(where: { !$1.contains($0) }) || my.entries.count > MyDockSettings.maxEntries { outside += 1 }
                let tiles = my.entries.map { DockTile(id: $0.id.uuidString, entry: $0, path: $0.path, name: $0.name) }
                if !DockRuler(my, size: my.iconSize).spots(tiles).length.isFinite { outside += 1 }
            }
            // What was read can be written and read again, and is then the same.
            guard let again = try? JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(read)), again == read else { unstable += 1; continue }
        }
        check("3000 broken settings files: all of them open (\(unread) not)", unread == 0)
        check("3000 broken settings files: no value ever outside its range (\(outside))", outside == 0)
        check("3000 broken settings files: saved again they stay the same (\(unstable) not)", unstable == 0)

        var moves = start.myDock, other = start.myDock
        moves.movement.curve = .bounce
        let kept = (try? DockFile.read(DockFile(moves).data())) ?? DockFile(start.myDock)
        kept.apply(to: &other)
        check("a profile and a Dock file keep how My Dock moves", other.movement == moves.movement)
        other.movement.curve = .elastic
        let older = (try? DockFile(start.myDock).data()).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }.map { $0.filter { $0.key != "movement" } }
        if let older, let data = try? JSONSerialization.data(withJSONObject: older) { (try? DockFile.read(data))?.apply(to: &other) }
        check("one from an older version leaves how it moves as it is", other.movement.curve == .elastic)

        // As it comes out of a file: that is what undo compares with.
        start.myDock.realHidingBefore = RealHiding(autohide: true, delay: 0.2)
        start = (try? JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(start))) ?? start
        // Undo: as many steps back as forward, always exactly at the start and the end.
        var wrongBack = 0, wrongForward = 0
        for _ in 0..<40 {
            var history = SettingsHistory(), now = start
            let count = Int.random(in: 1...45, using: &dice)
            for step in 0..<count {
                let before = now
                switch Int.random(in: 0..<16, using: &dice) {
                case 0: now.myDock.theme = DockTheme.allCases.randomElement(using: &dice)!
                case 1: now.myDock.iconSize = Double.random(in: 32...96, using: &dice)
                case 2: now.myDock.borderColour = now.myDock.borderColour == nil ? 77 : nil
                case 3: now.myDock.glassTint = now.myDock.glassTint == nil ? 88 : nil
                case 4: now.myDock.entries.shuffle(using: &dice)
                case 5: if !now.myDock.entries.isEmpty { now.myDock.entries.removeLast() }
                case 6: now.myDock.entries.append(.folder("N\(step)", ["/b.app"]))
                case 7: DockLook.builtIn.randomElement(using: &dice)!.apply(to: &now.myDock)
                case 8: Profiles.add("P\(step)", in: &now)
                case 9: if let id = now.profiles.randomElement(using: &dice)?.id { Profiles.use(id, in: &now) }
                case 10: if let id = now.profiles.randomElement(using: &dice)?.id { Profiles.remove(id, in: &now) }
                case 11: now.myDock.movement.curve = MoveCurve.allCases.randomElement(using: &dice)!
                case 12: now.myDock.match = now.myDock.match == nil ? MatchedLook(top: 3, bottom: 4, dark: false) : nil; if now.myDock.match == nil && now.myDock.theme == .match { now.myDock.theme = .sun }
                case 13: now.myDock.underMouse = HoverEffect.allCases.randomElement(using: &dice)!
                case 14: now.search.hotKey = HotKeyChoice.allCases.randomElement(using: &dice)!
                default: now.myDock.screen = now.myDock.screen == nil ? "y" : nil
                }
                if now.myDock.theme == .match && now.myDock.match == nil { now.myDock.theme = .sun }
                history.note(nil, from: before, to: now, at: Double(step) * 5)
            }
            let end = now
            while let back = history.undo(now) { now = back }
            if now != start { wrongBack += 1 }
            while let forward = history.redo(now) { now = forward }
            if now != end { wrongForward += 1 }
        }
        check("undo after up to 45 changes of any kind: exactly the start again (\(wrongBack) of 40 not)", wrongBack == 0)
        check("and redo: exactly the end again (\(wrongForward) of 40 not)", wrongForward == 0)
    }

    /// The mouse over My Dock, and My Dock in its place.
    /// The Dock at the top of the window: which part the mouse is on, and that the picture is as long as was counted.
    private static func stageMouse() {
        var my = MyDockSettings()
        my.entries = [.app("/a.app"), .app("/b.app"), .spacer(.line), .app("/c.app"), .spacer(.label, "Work"), .spacer(.space), .app("/d.app")]
        var wrong = 0, off = 0.0
        for side in [12.0, 34, 61.5] { for spacing in [0.04, 0.18, 0.5] {
            my.spacing = spacing
            let (spots, length) = DockRow.spots(my.entries, side: side, spacing: spacing)
            for (spot, entry) in zip(spots, my.entries) {
                let want = entry.space == nil ? StagePart.icon(entry.id) : .bar
                if DockRow.part(at: (spot.lowerBound + spot.upperBound) / 2, entries: my.entries, side: side, spacing: spacing) != want { wrong += 1 }
            }
            // Between the first two icons it goes from one straight to the other.
            for x in stride(from: spots[0].lowerBound, through: spots[1].upperBound, by: 0.5) where DockRow.part(at: x, entries: my.entries, side: side, spacing: spacing) == .bar { wrong += 1 }
            let picture = NSHostingView(rootView: DockRow(my: my, entries: my.entries, side: side).fixedSize())
            off = max(off, abs(picture.fittingSize.width - length))
        } }
        // Dragged to the middle of every place it lands exactly there, and the others keep their order.
        var badMoves = 0
        for side in [12.0, 34, 61.5] { for from in my.entries.indices { for to in my.entries.indices {
            var want = my.entries
            want.insert(want.remove(at: from), at: to)
            let spot = DockRow.spots(want, side: side, spacing: 0.18).tiles[to], id = my.entries[from].id
            if DockRow.moved(my.entries, id, to: (spot.lowerBound + spot.upperBound) / 2, side: side, spacing: 0.18).map(\.id) != want.map(\.id) { badMoves += 1 }
            if DockRow.moved(my.entries, id, to: -500, side: side, spacing: 0.18).first?.id != id || DockRow.moved(my.entries, id, to: 9000, side: side, spacing: 0.18).last?.id != id { badMoves += 1 }
        } } }
        check("an icon dragged in the window lands where the mouse is (\(badMoves) wrong)", badMoves == 0)
        check("dragging what is no longer there changes nothing", DockRow.moved(my.entries, UUID(), to: 50, side: 34, spacing: 0.18) == my.entries)
        check("the Dock in the window knows which icon the mouse is on, also between two (\(wrong) wrong)", wrong == 0)
        check("the Dock in the window is as long as was counted (\(off) off)", off < 3)
        check("an empty Dock in the window has only a bar", DockRow.part(at: 5, entries: [], side: 34, spacing: 0.18) == .bar)
    }

    /// Icons dragged on My Dock itself.
    private static func carrying() {
        var end = MyDockSettings()
        end.entries = [.app("/a.app"), .trash]
        end.add(.app("/b.app"))
        let last = end.entries.last?.isTrash == true && end.entries[1].path == "/b.app"
        end.entries = [.trash, .app("/a.app")]
        end.add(.app("/b.app"))
        check("something new comes before a Trash at the end, else at the end", last && end.entries.last?.path == "/b.app")
        let entries = [DockEntry.app("/a.app"), .app("/b.app"), .spacer(.space), .app("/c.app"), .spacer(.label, "Work"), .trash]
        let own = entries.map { DockTile(id: $0.id.uuidString, entry: $0, path: $0.path, name: $0.name) }
        let open = (0..<3).map { DockTile(id: "run:\($0)", path: "/r\($0).app", name: "R\($0)", isRunning: true, lineBefore: $0 == 0) }
        let all = own + open
        var wrong = 0, kept = 0, lost = 0
        for names in [false, true] { for vertical in [false, true] { for size in [20.0, 48, 96] {
            let ruler = DockRuler(size: size, spacing: 0.18, names: names, dots: .dot, vertical: vertical)
            for from in own.indices {
                for to in own.indices {
                    var want = own
                    want.insert(want.remove(at: from), at: to)
                    let spot = ruler.spots(want).tiles[to]
                    if ruler.moved(all, own[from].id, to: (spot.lowerBound + spot.upperBound) / 2) != want + open { wrong += 1 }
                }
                // Far behind the thin line it is the last of your own apps, never between the open ones.
                if ruler.moved(all, own[from].id, to: 9999).firstIndex(where: { $0.id == own[from].id }) != own.count - 1 { wrong += 1 }
            }
            for app in open {
                let at = all.firstIndex(of: app)!, rest = ruler.spots(all).tiles[at], middle = (rest.lowerBound + rest.upperBound) / 2
                // A little to the side, or further away: still only open. Between your own apps: there it stays.
                if ruler.moved(all, app.id, to: middle - 6) != all || ruler.moved(all, app.id, to: middle + 200) != all { kept += 1 }
                for to in 0...own.count {
                    var want = own
                    var stays = app
                    stays.lineBefore = false
                    want.insert(stays, at: to)
                    let spot = ruler.spots(want).tiles[to]
                    // Last of your own apps: its middle has to come over the thin line, a few points are not enough.
                    let moved = ruler.moved(all, app.id, to: to == own.count ? spot.lowerBound : (spot.lowerBound + spot.upperBound) / 2)
                    if moved.map(\.id) != (want + open.filter { $0.id != app.id }).map(\.id) || moved.filter(\.lineBefore).count != 1 || moved[want.count].lineBefore != true { wrong += 1 }
                }
            }
        } } }
        check("an icon dragged on My Dock lands where the mouse is (\(wrong) wrong)", wrong == 0)
        check("an open app only stays in My Dock when it is put between your own apps", kept == 0)
        let ruler = DockRuler(size: 48)
        check("without apps of your own, or an icon that is gone, nothing moves", ruler.moved(open, open[1].id, to: 0) == open && ruler.moved(all, "gone", to: 0) == all)
        // Over the middle of a group: into it, and the group waits there. Past the middle: it steps aside as every icon does.
        var groupWrong = 0
        for names in [false, true] { for vertical in [false, true] { for size in [20.0, 48, 96] {
            let ruler = DockRuler(size: size, spacing: 0.18, names: names, dots: .dot, vertical: vertical)
            var mixed = own
            let group = DockEntry.folder("G", ["/x.app"])
            mixed.insert(DockTile(id: group.id.uuidString, entry: group, name: "G"), at: 2)
            let with = mixed + open, spots = ruler.spots(with).tiles, spot = spots[2], long = spot.upperBound - spot.lowerBound
            for from in with.indices where from != 2 {
                let id = with[from].id, over = ruler.carried(with, id, to: spot.lowerBound + long / 2)
                if with[from].path == nil { if over.group != nil { groupWrong += 1 }; continue }
                if over.group != with[2].id { groupWrong += 1 }
                // While the app is over it, the group is at its own place on the screen (behind the line there is a little less room).
                let now = ruler.spots(over.order), at = over.order.firstIndex { $0.id == with[2].id }!
                if with[from].entry != nil, abs(now.tiles[at].lowerBound - spot.lowerBound) > 0.01 { groupWrong += 1 }
                let far = from < 2 ? spot.upperBound - 1 : spot.lowerBound + 1, past = ruler.carried(with, id, to: far)
                let order = past.order.map(\.id)
                if past.group != nil || (order.firstIndex(of: id)! > order.firstIndex(of: with[2].id)!) != (from < 2) { groupWrong += 1 }
            }
        } } }
        check("an app dragged on a group goes into it, and past it beside it (\(groupWrong) wrong)", groupWrong == 0)
        // An app that is away for now has no tile, and keeps its place in the list.
        let seen = own.filter { $0.path != "/b.app" }
        for from in seen.indices { for to in seen.indices {
            var order = seen
            order.insert(order.remove(at: from), at: to)
            let new = MyDock.entries(entries, with: order, moved: seen[from].id, as: seen[from].entry!)
            if Set(new.map(\.id)) != Set(entries.map(\.id)) || new.filter({ $0.path != "/b.app" }).map(\.id.uuidString) != order.map(\.id) { lost += 1 }
        } }
        check("dragging never loses an app, also not one that is away for now", lost == 0)
        let spot = ruler.spots(own).tiles[4]
        check("a label can be dragged too, above the bar there is nothing", ruler.grab(along: (spot.lowerBound + spot.upperBound) / 2, across: 20, in: own) == 4 && ruler.grab(along: 60, across: 200, in: own) == nil)
    }

    private static func dockMouse() {
        func app(_ n: Int) -> DockTile { DockTile(id: "\(n)", entry: nil, path: "/a\(n).app", name: "App \(n)") }
        var holes = 0, misses = 0, longest = 0.0
        for names in [false, true] { for vertical in [false, true] { for spacing in [0.04, 0.18, 0.5] { for size in [32.0, 55.4, 96] { for count in [1, 2, 8, 20] {
            let ruler = DockRuler(size: size, spacing: spacing, names: names, dots: .rainbow, vertical: vertical)
            var tiles = (0..<count).map(app)
            if count > 2 { tiles[count - 1].lineBefore = true }
            let rest = ruler.spots(tiles)
            for x in stride(from: 0, through: rest.length, by: rest.length / 997) {
                guard let id = ruler.tile(along: x, across: 10, in: tiles, holds: false), let index = tiles.firstIndex(where: { $0.id == id }) else { holes += 1; continue }
                // The icon that lights up is the one you see under the mouse once it has grown: a click opens that one.
                let grown = ruler.spots(tiles) { HoverEffect.magnify.pose(distance: Double(abs($0 - index))).scale }
                let seen = x + (grown.length - rest.length) / 2, spot = grown.tiles[index]
                let edge = (index == 0 && x < rest.tiles[0].lowerBound) || (index == count - 1 && x > rest.tiles[index].upperBound)
                let off = max(spot.lowerBound - seen, seen - spot.upperBound, 0)
                longest = max(longest, off / size)
                // Around the thin line before the open apps there is twice the room.
                let line = count > 2 && index >= count - 2
                if !edge && off > ruler.gap / (line ? 1 : 2) + 2 { misses += 1 }
            }
        } } } } }
        check("the mouse along My Dock is always over an icon, also between two", holes == 0)
        check("the icon that lights up is the one under the mouse (\(misses) not, at most \((longest * 100).rounded())% of an icon off)", misses == 0)
        let ruler = DockRuler(size: 50, dots: .dot)
        var three = [app(0), app(1), app(2)]
        three[1].entry = .spacer(.space)
        check("a space lights nothing up", ruler.tile(along: ruler.spots(three).tiles[1].lowerBound + 10, across: 10, in: three, holds: false) == nil)
        check("above the bar is gone, unless an icon already sticks out there", ruler.tile(along: 30, across: ruler.thickness + 10, in: three, holds: false) == nil
              && ruler.tile(along: 30, across: ruler.thickness + 10, in: three, holds: true) == "0" && ruler.tile(along: 30, across: ruler.thickness + 40, in: three, holds: true) == nil)
        carrying()
        let window = NSRect(x: 396, y: 2, width: 720, height: 144), bar = MyDock.bar(in: window, edge: .bottom, length: 500, thickness: 70)
        check("the bar is smaller than its window: beside and above it My Dock may hide", !bar.contains(NSPoint(x: 756, y: 120)) && !bar.contains(NSPoint(x: 420, y: 30)) && bar.contains(NSPoint(x: 756, y: 30)))

        let screen = NSRect(x: 0, y: 0, width: 1512, height: 982), old = NSRect(x: 0, y: 76, width: 1512, height: 874)
        check("My Dock goes to the edge once the Dock of macOS hides, also when macOS still keeps its room", MyDock.room(screen, visible: old, dockHides: true) == NSRect(x: 0, y: 0, width: 1512, height: 950))
        check("My Dock stays above a Dock of macOS that shows", MyDock.room(screen, visible: old, dockHides: false) == old)
        for vertical in [false, true] {
            let tiles = (0..<16).map(app), room = vertical ? 910.0 : 1472, ruler = DockRuler(size: 60, names: true, dots: .rainbow, vertical: vertical)
            let size = MyDock.fitted(tiles: tiles, ruler: ruler, room: room), fits = DockRuler(size: size, names: true, dots: .rainbow, vertical: vertical)
            check("with names \(vertical ? "at the side" : "at the bottom") all apps stay on the screen", fits.spots(tiles).length + size * 1.4 <= room && size > 14)
        }
        let own = RealHiding(autohide: true, delay: 0.2, minimizeIntoApp: true, keepsMinimize: true)
        check("hiding off and on again quickly keeps how the Dock of macOS was", MyDock.before(.forMyDock, old: nil, known: own) == own)
        check("a Dock someone changed meanwhile counts as it is now", MyDock.before(own, old: nil, known: RealHiding(autohide: false, delay: nil)) == own)
        check("left hidden by an old Dockiko: the normal Dock comes back", !MyDock.before(.forMyDock, old: nil, known: nil).autohide)

        let settings = AppSettings.shared, kept = settings.values
        defer { settings.change { $0 = kept } }
        settings.change { $0.knowsBasics = false }
        ViewState.shared.show(.myDock)
        let stays = !settings.values.knowsBasics
        ViewState.shared.show(.myDock, .icons)
        check("the welcome never hides a setting you go to", stays && settings.values.knowsBasics)
    }

    /// Profiles: switching keeps changes, leaves the rest of My Dock alone, and old settings without profiles still load.
    private static func myDockLimits() {
        let settings = AppSettings.shared, my = MyDock.shared, kept = settings.values
        defer { settings.change { $0 = kept } }
        settings.change { $0.myDock.isOn = false; $0.myDock.entries = (0..<MyDockSettings.maxEntries).map { _ in .folder("F") } }
        my.keep("/System/Applications/Notes.app")
        my.add([URL(fileURLWithPath: "/System/Applications/Chess.app")])
        check("keeping an app stops at \(MyDockSettings.maxEntries), as loading does", settings.values.myDock.entries.count == MyDockSettings.maxEntries)
        my.startAgain()
        check("Start again fills My Dock and leaves it off", !settings.values.myDock.isOn && settings.values.myDock.isFilled
              && settings.values.myDock.entries.contains { $0.path == "/System/Library/CoreServices/Finder.app" })
        settings.change { $0.myDock.entries = [.app("/System/Applications/Notes.app"), .folder("Games", ["/System/Applications/Chess.app"]), .app("/System/Applications/Mail.app")] }
        let games = settings.values.myDock.entries[1]
        my.remove(games.id)
        check("removing keeps what was removed", my.lastRemoved?.entry == games && settings.values.myDock.entries.count == 2)
        my.undoRemove()
        check("Put back: the folder comes back in its place, with its apps", settings.values.myDock.entries.map(\.id)[1] == games.id
              && settings.values.myDock.entries[1].apps == ["/System/Applications/Chess.app"] && my.lastRemoved == nil)
        my.drop([URL(fileURLWithPath: "/System/Applications/Chess.app"), URL(fileURLWithPath: "/System/Applications/Maps.app"), URL(fileURLWithPath: "/tmp/a.txt")], into: games.id)
        check("apps dropped on a folder go into it, once, and nothing else", settings.values.myDock.entries[1].apps == ["/System/Applications/Chess.app", "/System/Applications/Maps.app"])
        my.remove(settings.values.myDock.entries[0].id)
        settings.change { Profiles.add("Other", in: &$0) }
        my.undoRemove()
        check("after switching profile, Put back does not bring the other profile's app", !settings.values.myDock.entries.contains { $0.path == "/System/Applications/Notes.app" })
        settings.change { $0.profiles = []; $0.activeProfile = nil; $0.myDock.entries.insert(.app("/System/Applications/Notes.app"), at: 0) }
        my.forgetRemovedOnSwitch()
        my.undoRemove()
        check("putting back twice does nothing more", settings.values.myDock.entries.count == 3)

        let screen = NSRect(x: 0, y: 0, width: 1512, height: 982)
        func window(_ w: Double, _ h: Double, layer: Int = 0, pid: Int32 = 1) -> [String: Any] {
            [kCGWindowLayer as String: layer, kCGWindowOwnerPID as String: pid,
             kCGWindowBounds as String: CGRect(x: 0, y: 0, width: w, height: h).dictionaryRepresentation as NSDictionary]
        }
        check("a full screen app is seen", MyDock.fillsScreen(screen, windows: [window(1512, 982)], own: 99, mainTop: 982))
        check("a big window below the menu bar is no full screen", !MyDock.fillsScreen(screen, windows: [window(1512, 949)], own: 99, mainTop: 982))
        func at(_ y: Double, _ h: Double) -> [String: Any] {
            [kCGWindowLayer as String: 0, kCGWindowOwnerPID as String: Int32(1), kCGWindowBounds as String: ["X": 0.0, "Y": y, "Width": 1512.0, "Height": h]]
        }
        // Measured on a MacBook with a notch of 32 points: a real full screen window, and one made as big as possible.
        check("full screen beside a notch is seen", MyDock.fillsScreen(screen, windows: [at(33, 949)], own: 99, mainTop: 982, notch: 32))
        check("as big as possible beside a notch is no full screen", !MyDock.fillsScreen(screen, windows: [at(32, 950)], own: 99, mainTop: 982, notch: 32))
        check("the menu bar or Dockiko itself is no full screen", !MyDock.fillsScreen(screen, windows: [window(1512, 982, layer: 25), window(1512, 982, pid: 99)], own: 99, mainTop: 982))

        my.hovered = "a tile that is gone"
        my.rebuild()
        check("a tile that went away is no longer under the mouse", my.hovered == nil)
    }

    private static func profiles(_ folder: URL) {
        var prefs = Preferences()
        prefs.myDock.isOn = true
        prefs.myDock.hidesRealDock = true
        prefs.myDock.entries = [DockEntry(name: "Notes", path: "/System/Applications/Notes.app")]
        prefs.myDock.theme = .night
        let work = Profiles.add("  Work  ", in: &prefs)
        check("a profile keeps the Dock as it is and is in use", work != nil && prefs.activeProfile == work && prefs.profiles.first?.name == "Work")
        prefs.myDock.theme = .sun
        let free = Profiles.add("Free time", in: &prefs)!
        check("a change goes into the profile in use, a new profile starts as a copy",
              prefs.profiles.first?.dock.theme == .sun && prefs.activeProfile == free && prefs.myDock.theme == .sun)
        prefs.myDock.entries = [DockEntry(name: "Chess", path: "/System/Applications/Chess.app")]
        Profiles.use(work!, in: &prefs)
        prefs.myDock.theme = .night
        Profiles.use(free, in: &prefs)
        Profiles.use(work!, in: &prefs)
        check("switching puts the apps and look of the profile in My Dock",
              prefs.myDock.theme == .night && prefs.myDock.entries.map(\.path) == ["/System/Applications/Notes.app"] && prefs.activeProfile == work)
        check("switching leaves My Dock on and the real Dock hidden", prefs.myDock.isOn && prefs.myDock.hidesRealDock)
        prefs.myDock.edge = .left
        Profiles.use(free, in: &prefs)
        check("the other profile comes back as it was", prefs.myDock.theme == .sun && prefs.myDock.entries.map(\.path) == ["/System/Applications/Chess.app"])
        Profiles.use(work!, in: &prefs)
        check("a change made in a profile is still there when you come back", prefs.myDock.edge == .left)
        check("an empty name gives no profile", Profiles.add("   ", in: &prefs) == nil)
        for n in 0..<20 { Profiles.add("P\(n)", in: &prefs) }
        check("at most 10 profiles", prefs.profiles.count == Profiles.max)
        check("a long name is cut", Profiles.cleanName(String(repeating: "a", count: 300)).count == Profiles.maxName)
        Profiles.rename(free, to: "Games", in: &prefs)
        check("a profile can get another name", prefs.profiles.contains { $0.id == free && $0.name == "Games" })
        let before = prefs.myDock
        Profiles.remove(prefs.activeProfile!, in: &prefs)
        check("removing a profile leaves My Dock as it is", prefs.myDock == before && prefs.activeProfile == nil)

        let file = folder.appendingPathComponent("profiles.json")
        let saved = AppSettings(file: file)
        saved.change { $0 = prefs }
        saved.saveNow()
        check("profiles are kept after a restart", AppSettings(file: file).values.profiles == prefs.profiles)
        let old = #"{"language":"nl","myDock":{"isOn":true,"theme":"night"}}"#
        try? Data(old.utf8).write(to: file)
        let loaded = AppSettings(file: file).values
        check("settings without profiles still load", loaded.profiles.isEmpty && loaded.activeProfile == nil && loaded.myDock.theme == .night)
        let lost = #"{"activeProfile":"6F9619FF-8B86-D011-B42D-00C04FC964FF","profiles":[]}"#
        try? Data(lost.utf8).write(to: file)
        check("a profile in use that is gone is forgotten", AppSettings(file: file).values.activeProfile == nil)
    }

    /// Only real apps get a tile among the open apps: no "exec" blocks of tools or test copies.
    /// A new icon on an app (as Ikooniko sets it) is noticed, and the kept icon is forgotten.
    private static func iconWatch(_ folder: URL) {
        let watch = IconWatch.shared
        watch.start()
        func wait(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        let app = folder.appendingPathComponent("Icons/Some.app/Contents", isDirectory: true)
        try? FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        let path = app.deletingLastPathComponent().path
        watch.watch([path])
        check("an app in My Dock is watched", watch.watched == [path])
        let old = Apps.icon(path), turn = watch.turn
        let red = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }
        _ = NSWorkspace.shared.setIcon(red, forFile: path, options: [])
        wait(1.2)
        check("a new icon is noticed once, not for every small change", watch.turn == turn + 1)
        check("and My Dock shows the new icon", Apps.icon(path) !== old)
        let kept = Apps.icon(path)
        Apps.forgetChangedIcons()
        check("the search bar does not draw the icon of the same app again", Apps.icon(path) === kept)
        // An update puts another app in the same place.
        try? FileManager.default.removeItem(atPath: path)
        try? FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        Apps.forgetChangedIcons()
        check("the search bar shows the icon of an updated app", Apps.icon(path) !== kept)
        Apps.forgetIcons()
        let small = Apps.icon(path, small: true)
        check("a list gets a small icon, My Dock the big one, and then both share that", small.representations.map(\.pixelsWide).max() == 128 && Apps.icon(path, small: true) === small
              && Apps.icon(path).representations.map(\.pixelsWide).max() == 288 && Apps.icon(path, small: true) === Apps.icon(path))
        wait(0.6)
        let before = watch.turn
        DistributedNotificationCenter.default().postNotificationName(IconWatch.ikooniko, object: nil, userInfo: nil, deliverImmediately: true)
        for _ in 0..<20 { DistributedNotificationCenter.default().postNotificationName(IconWatch.ikooniko, object: nil, userInfo: nil, deliverImmediately: true) }
        wait(1.5)
        check("a message from Ikooniko draws the icons again, once for many", watch.turn == before + 1)
        let many = Set((0..<(IconWatch.maxWatched + 20)).map { _ in path })
            .union((0..<(IconWatch.maxWatched + 20)).map { folder.appendingPathComponent("Icons/\($0).app").path })
        for path in many { try? FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true) }
        watch.watch(many)
        check("never more than \(IconWatch.maxWatched) folders watched", watch.watched.count == IconWatch.maxWatched)
        watch.watch([])
        check("apps that left My Dock are not watched anymore", watch.watched.isEmpty)
    }

    private static func openApps(_ folder: URL) {
        let fake = folder.appendingPathComponent("exec.app")
        try? FileManager.default.createDirectory(at: fake, withIntermediateDirectories: true)
        check("a real app gets a tile", MyDock.isDockApp(path: "/System/Library/CoreServices/Finder.app", id: "com.apple.finder"))
        check("a tool without an app bundle does not", !MyDock.isDockApp(path: "/private/tmp/build/debug/exec", id: nil))
        check("an app bundle without a name (ID) does not", !MyDock.isDockApp(path: fake.path, id: nil))
        check("an app that is gone does not", !MyDock.isDockApp(path: folder.appendingPathComponent("Gone.app").path, id: "com.example.gone"))
        check("a test copy of Dockiko does not", !MyDock.isDockApp(path: fake.path, id: "io.github.catelixs.dockiko", ownPath: "/Applications/Dockiko.app", ownID: "io.github.catelixs.dockiko"))
    }

    /// Only a real release of Dockiko itself is taken as an update.
    private static func updates() {
        func answer(_ address: String, tag: String = "v0.2.0", size: Int = 3_000_000) -> Data {
            try! JSONSerialization.data(withJSONObject: ["tag_name": tag, "assets": [["name": "Dockiko.dmg", "browser_download_url": address, "size": size, "digest": "sha256:" + String(repeating: "a", count: 64)]]])
        }
        let ours = "https://github.com/catelixs/Dockiko/releases/download/v0.2.0/Dockiko.dmg"
        check("a release of Dockiko is an update", Updater.release(from: answer(ours))?.version == "0.2.0")
        check("a file from another website is not", Updater.release(from: answer("https://example.com/Dockiko.dmg")) == nil)
        check("a file from another project on GitHub is not", Updater.release(from: answer("https://github.com/someone/Dockiko/releases/download/v0.2.0/Dockiko.dmg")) == nil)
        check("a way around with .. is not", Updater.release(from: answer("https://github.com/catelixs/Dockiko/releases/download/../../../someone/x/Dockiko.dmg")) == nil)
        check("a huge file is not", Updater.release(from: answer(ours, size: 2_000_000_000)) == nil)
        check("an odd version name is not", Updater.release(from: answer(ours, tag: "v1.0; rm")) == nil)
    }

    /// A picture or GIF of your own under open apps.
    private static func ownMarks() {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("dockiko-mark-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        /// A see-through picture with one small block, a bit further in each frame.
        func gif(_ name: String, frames: Int, width: Int = 200, height: Int = 100, empty: Bool = false) -> URL {
            let url = folder.appendingPathComponent(name)
            let target = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames, nil)!
            for n in 0..<frames {
                let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                c.setFillColor(NSColor.red.cgColor)
                if !empty { c.fill(CGRect(x: 90 + n % 10, y: 40, width: 20, height: 20)) }
                CGImageDestinationAddImage(target, c.makeImage()!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.05]] as CFDictionary)
            }
            CGImageDestinationFinalize(target)
            return url
        }
        let mark = OwnMark(file: folder.appendingPathComponent("Own mark.png"))
        check("no own mark at the start", !mark.exists)
        check("a GIF becomes an own mark", mark.take(gif("a.gif", frames: 10)) && mark.frames?.images.count == 10 && mark.frames?.images.first?.width == OwnMark.pixels)
        if let image = mark.frames?.images.first {
            let rep = NSBitmapImageRep(cgImage: image)
            // The block was a tenth of the picture; without the empty edge it fills most of it.
            check("its empty edge is cut off, so it fits", (rep.colorAt(x: 4, y: 32)?.alphaComponent ?? 0) > 0.9)
        }
        let again = OwnMark(file: mark.file)
        check("it is still there and moving after a restart", again.frames?.images.count == 10 && abs((again.frames?.times.reduce(0, +) ?? 0) - 0.5) < 0.02)
        check("a long GIF is made shorter but takes as long", { mark.take(gif("long.gif", frames: 150)) && (mark.frames?.images.count ?? 99) <= OwnMark.maxFrames
            && abs((mark.frames?.times.reduce(0, +) ?? 0) - 7.5) < 0.1 }())
        let count = mark.frames?.images.count
        let text = folder.appendingPathComponent("text.gif"), broken = folder.appendingPathComponent("broken.gif"), big = folder.appendingPathComponent("big.png")
        try? Data("hello".utf8).write(to: text)
        try? (try? Data(contentsOf: gif("b.gif", frames: 3)))?.prefix(40).write(to: broken)
        FileManager.default.createFile(atPath: big.path, contents: nil)
        if let file = try? FileHandle(forWritingTo: big) { try? file.truncate(atOffset: UInt64(OwnMark.maxBytes) + 1); try? file.close() }
        check("a text, a broken file, an empty picture, a folder or a huge file is refused, and the mark before stays",
              [text, broken, big, folder, gif("empty.gif", frames: 2, empty: true), folder.appendingPathComponent("gone.gif")].allSatisfy { !mark.take($0) } && mark.frames?.images.count == count)
        check("a picture that is one line does no harm", mark.take(gif("line.gif", frames: 1, width: 3000, height: 60)))
    }

    /// Emptying the Trash with a made-up Finder: it never goes further than what the user agreed to.
    private static func emptyTheTrash() {
        func play(_ counts: [Trash.Answer], agrees: [Bool], end: Trash.Answer? = nil) -> (asked: [Int], emptied: Int, told: [Trash.Answer]) {
            var left = counts, yes = agrees, asked: [Int] = [], emptied = 0, told: [Trash.Answer] = []
            Trash.emptying(count: { left.count > 1 ? left.removeFirst() : left[0] }, confirm: { asked.append($0); return yes.isEmpty ? false : yes.removeFirst() },
                           empty: { emptied += 1; return end }, tell: { told.append($0) })
            return (asked, emptied, told)
        }
        check("emptying: Cancel leaves everything", play([.items(3)], agrees: [false]) == ([3], 0, []))
        check("emptying: after a yes it goes once", play([.items(3)], agrees: [true]) == ([3], 1, []))
        check("emptying: what comes in while the question is open is asked about again", play([.items(3), .items(5)], agrees: [true, true]) == ([3, 5], 1, [])
              && play([.items(3), .items(5)], agrees: [true, false]) == ([3, 5], 0, []) && play([.items(3), .items(2)], agrees: [true]) == ([3], 1, []))
        check("emptying: an empty Trash, a refusal or no number never empties", play([.items(0)], agrees: [true]) == ([], 0, [.items(0)])
              && play([.refused], agrees: [true]) == ([], 0, [.refused]) && play([.failed], agrees: [true]) == ([], 0, [.failed])
              && play([.items(-1)], agrees: [true]) == ([], 0, [.items(-1)]) && play([.items(3), .refused], agrees: [true]) == ([3], 0, [.refused])
              && play([.items(3), .items(0)], agrees: [true]) == ([3], 0, [.items(0)]))
        check("emptying: when Finder fails, that is told", play([.items(3)], agrees: [true], end: .failed) == ([3], 1, [.failed]))
        // As in askToEmpty: a question from the side, and the main queue goes on while it is open.
        var moved = false, answer = 0
        DispatchQueue.global().async {
            answer = Trash.onMain {
                DispatchQueue.main.async { moved = true }
                let end = Date().addingTimeInterval(2)
                while !moved, Date() < end { RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05)) }
                return 7
            }
        }
        let end = Date().addingTimeInterval(4)
        while answer == 0, Date() < end { RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05)) }
        check("My Dock goes on while Dockiko asks something about the Trash", moved && answer == 7)
        let before = TrashPicture.mix, one = TrashPicture.image(.half)
        TrashPicture.forget()
        check("another look of the icons of macOS draws the bin again, with the same rubbish", TrashPicture.mix == before && (!DockGlass.isPossible || TrashPicture.image(.half) !== one))
    }

    /// The calm style can be read on every theme, light and dark, and every setting and button says what it does.
    private static func calmStyle() {
        func over(_ top: NSColor, _ below: NSColor) -> NSColor {
            let t = top.usingColorSpace(.sRGB)!, b = below.usingColorSpace(.sRGB)!, a = t.alphaComponent
            func mix(_ one: CGFloat, _ two: CGFloat) -> CGFloat { one * a + two * (1 - a) }
            return NSColor(srgbRed: mix(t.redComponent, b.redComponent), green: mix(t.greenComponent, b.greenComponent), blue: mix(t.blueComponent, b.blueComponent), alpha: 1)
        }
        func contrast(_ one: NSColor, _ two: NSColor) -> Double {
            let l = [one.brightnessForEye, two.brightnessForEye].sorted()
            return Double((l[1] + 0.05) / (l[0] + 0.05))
        }
        var unclear: [String] = []
        for theme in UITheme.allCases {
            for dark in [true, false] {
                let style = UIStyle(theme, dark: dark), app = NSColor(srgbRed: 0xF2 / 255.0, green: 0xB6 / 255.0, blue: 0x32 / 255.0, alpha: dark ? 0.17 : 0.13)
                for back in style.colours {
                    let card = over(style.box, back)
                    // Text on the window itself is never grey.
                    let loose = contrast(over(NSColor(white: dark ? 1 : 0, alpha: 0.85), back), back)
                    if loose < 4.5 { unclear.append("window \(theme) \(dark ? "dark" : "light") \(String(format: "%.1f", loose))") }
                    // On a card, and on the Dock at the top with its breath of yellow.
                    for (place, ground) in [("card", card)] + (style.isPlain ? [("top", over(app, card))] : []) {
                        for (name, colour) in [("quiet", FamilyColour.quiet), ("notice", FamilyColour.notice)] {
                            let c = contrast(FamilyColour.fixed(colour, dark: dark), ground)
                            if c < 4.5 { unclear.append("\(name) \(place) \(theme) \(dark ? "dark" : "light") \(String(format: "%.1f", c))") }
                        }
                    }
                }
                let c = contrast(UIStyle.onAccent(theme, dark: dark), UIStyle.accent(theme, dark: dark))
                if c < 4.5 { unclear.append("button \(theme) \(dark ? "dark" : "light") \(String(format: "%.1f", c))") }
            }
        }
        check("text can be read on every theme \(unclear)", unclear.isEmpty)

        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        var silent: [String] = []
        for name in ["MainView.swift", "MyDockPages.swift", "Customise.swift", "Tidy.swift", "Stage.swift"] {
            let text = (try? String(contentsOf: sources.appendingPathComponent(name), encoding: .utf8)) ?? ""
            for line in text.components(separatedBy: "\n") where line.contains("Row(") && line.contains("L(\"") && line.contains("help: \"\"") { silent.append(line) }
        }
        check("no setting is without a word about what it does \(silent)", silent.isEmpty)
        check("every page and part says what is in it", AppTab.allCases.allSatisfy { tab in !tab.text.isEmpty && tab.sections.allSatisfy { !$0.text.isEmpty } })
        var glass = MyDockSettings()
        (glass.theme, glass.opacity, glass.blur) = (.glass, 0.25, false)
        for kind in [DockGlass.real, .clear] where DockGlass.isPossible {
            glass.glass = kind
            let drawn = MyDockBackground.drawn(glass, calm: false)
            check("\(kind) glass keeps its effect, also see-through and without blur", drawn.opacity == 1 && drawn.blur && !MyDockBackground.drawn(glass, calm: true).blur)
        }
        check("the Trash has five levels, from empty to heaped", [0, 1, 9, 10, 49, 50, 199, 200, 90_000].map { TrashLevel(count: $0).rawValue } == [0, 1, 1, 2, 2, 3, 3, 4, 4])
        var mixes = Set<Data?>(), tooHigh = 0, kinds = Set<Rubbish.Kind>()
        for seed in 1...30 as ClosedRange<UInt64> {
            var one = Rubbish(seed: seed), again = Rubbish(seed: seed)
            let low = one.pile(top: 0.24), high = again.pile(top: 0.8)
            // What was in it stays when more comes in.
            if low.isEmpty || !low.allSatisfy({ piece in high.contains { $0.at == piece.at && $0.kind == piece.kind && $0.colour == piece.colour } }) { tooHigh += 1 }
            tooHigh += one.heap().filter { $0.at.y + $0.size * 0.65 > 1.01 }.count
            kinds.formUnion(high.map(\.kind))
        }
        for seed in 1...3 as ClosedRange<UInt64> { TrashPicture.newMix(seed); mixes.insert(TrashPicture.image(.half).tiffRepresentation) }
        check("rubbish: every bin another mix, what is in it stays, nothing cut off (\(tooHigh) wrong)", tooHigh == 0 && kinds.count == Rubbish.Kind.allCases.count && (!DockGlass.isPossible || mixes.count == 3))
        check("every level has a picture of its own", !DockGlass.isPossible || Set(TrashLevel.allCases.map { TrashPicture.image($0).tiffRepresentation }).count == 5)
        let bin = FileManager.default.temporaryDirectory.appendingPathComponent("dockiko-bin-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        var counts = [TrashState.count(in: bin.path)]
        for n in 1...12 { try? Data().write(to: bin.appendingPathComponent("\(n)")) }
        try? Data().write(to: bin.appendingPathComponent(".DS_Store"))
        try? FileManager.default.createDirectory(at: bin.appendingPathComponent("folder"), withIntermediateDirectories: true)
        counts.append(TrashState.count(in: bin.path))
        try? FileManager.default.removeItem(at: bin)
        counts.append(TrashState.count(in: bin.path))
        check("the number in the Trash is right, without looking inside \(counts)", counts == [0, 13, 0])
        check("only a refusal by macOS sends you to System Settings", Trash.meaning(-1743) == .refused && Trash.meaning(-1712) == .busy && Trash.meaning(-128) == .stopped && Trash.meaning(-600) == .failed && Trash.meaning(nil) == .failed)
        check("before the Trash is emptied Dockiko says how much goes away", Trash.confirmText(1).contains("1 ") && Trash.confirmText(12).contains("12"))
        emptyTheTrash()
        let panel = DockPanel(), key = NSApp?.keyWindow, main = NSApp?.mainWindow
        panel.wakeGlass()
        check("My Dock keeps its glass awake and takes nothing from the window in use", panel.isMainWindow && !panel.isKeyWindow && !panel.canBecomeKey
              && NSApp?.keyWindow === key && NSApp?.mainWindow === main)
        glass.glass = .blur
        check("the soft blur and the other themes still fade", MyDockBackground.drawn(glass, calm: false) == (0.25, false) && { glass.theme = .sun; glass.glass = .clear; return MyDockBackground.drawn(glass, calm: false).opacity == 0.25 }())
        let state = ViewState(), hidden = SettingsPlace.all.filter { $0.more != nil }
        hidden.forEach { state.show($0) }
        check("what is behind More opens when you search for it", state.openMore == [.bar, .movement, .windows, .settings] && hidden.count == 9)
    }

    /// Every text in the code has a Dutch entry, and no entry is empty.
    private static func translations() {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        var missing: [String] = []
        let pattern = try! NSRegularExpression(pattern: #"\bL\("((?:[^"\\]|\\.)*)""#)
        for file in (try? FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "swift" {
            guard !file.lastPathComponent.hasPrefix("Nuviko"), let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(match.range(at: 1), in: text) else { continue }
                // The text as Swift reads it: \" is a quote.
                let key = String(text[range]).replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\n", with: "\n")
                if Translations.dutch[key] == nil { missing.append(key) }
            }
        }
        if !missing.isEmpty { print("       missing in Dutch:\n" + Set(missing).sorted().map { "         \"\($0)\"" }.joined(separator: "\n")) }
        check("every text has a Dutch translation", missing.isEmpty)
        check("no Dutch translation is empty", Translations.dutch.values.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        let formats = Translations.dutch.filter { $0.key.components(separatedBy: "%@").count != $0.value.components(separatedBy: "%@").count }
        check("translations keep their %@ places", formats.isEmpty)
        Translations.use("nl")
        check("Dutch is used when chosen", L("Apply") == "Toepassen")
        check("the Space theme and the space bar have their own Dutch word", UITheme.space.title == "Ruimte" && HotKeyChoice.optionSpace.title == "⌥ Spatie")
        Translations.use("en")
        check("English is used when chosen", L("Apply") == "Apply")
    }

    private static func calculator() {
        func near(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 1e-9 } ?? false }
        check("12*4+3 is 51", near(Calculator.evaluate("12*4+3"), 51))
        check("brackets come first", near(Calculator.evaluate("(5+3)/2"), 4))
        check("a comma is a decimal point", near(Calculator.evaluate("1,5+1"), 2.5))
        check("× and ÷ work", near(Calculator.evaluate("6×7÷2"), 21))
        check("percent", near(Calculator.evaluate("200*10%"), 20))
        check("powers go from the right", near(Calculator.evaluate("2^3^2"), 512))
        check("minus in front", near(Calculator.evaluate("-3+5"), 2))
        check("dividing by zero gives nothing", Calculator.evaluate("1/0") == nil)
        check("half a sum gives nothing", Calculator.evaluate("5-") == nil && Calculator.evaluate("((2)") == nil && Calculator.evaluate("1..2+1") == nil)
        check("words are no sum", Calculator.evaluate("safari") == nil && !Calculator.looksLikeSum("2024 report"))
        check("very deep brackets do no harm", Calculator.evaluate(String(repeating: "(", count: 150) + "1" + String(repeating: ")", count: 150)) == nil)
        check("a very long text is no sum", Calculator.evaluate(String(repeating: "1+", count: 200) + "1") == nil)
        check("an answer reads well in Dutch", Calculator.format(2.5, dutch: true) == "2,5" && Calculator.format(1234, dutch: false) == "1,234")
    }

    private static func settings(_ folder: URL) {
        let file = folder.appendingPathComponent("settings.json")
        let fresh = AppSettings(file: file)
        check("a new Mac starts fresh", fresh.isFirstStart && !fresh.isDamaged && fresh.values == Preferences())
        fresh.change { $0.myDock.entries = [.folder("Games", ["/System/Applications/Chess.app"])]; $0.myDock.theme = .night }
        fresh.saveNow()
        let again = AppSettings(file: file)
        check("settings come back after a restart", again.values.myDock.theme == .night && again.values.myDock.entries.first?.apps == ["/System/Applications/Chess.app"])

        try? Data(#"{"language":"nl","myDock":{"iconSize":9999,"theme":"nonsense","entries":[{"name":"x"}]},"search":{"hotKey":"what"}}"#.utf8).write(to: file)
        let odd = AppSettings(file: file)
        check("odd values get their default, the rest stays", odd.values.language == "nl" && odd.values.myDock.iconSize == 96 && odd.values.myDock.theme == .sun
              && odd.values.search.hotKey == .optionSpace && odd.values.myDock.entries.count == 1 && !odd.isDamaged)

        let busy = AppSettings(file: file)
        for size in 0..<1000 { busy.change { $0.myDock.iconSize = Double(32 + size % 60); $0.myDock.isOn.toggle() } }
        busy.change { $0.myDock.iconSize = 77 }
        busy.saveNow()
        check("1000 quick changes: the last one is saved", AppSettings(file: file).values.myDock.iconSize == 77)
        // A profile with a broken Dock: the good one stays, and a copy of the file is kept.
        let good = DockProfile(name: "Work", dock: DockFile(MyDockSettings()))
        let goodJSON = String(data: (try? JSONEncoder().encode([good])) ?? Data(), encoding: .utf8)!.dropFirst().dropLast()
        try? Data(#"{"profiles":[{"name":"Broken"},"#.utf8 + Data(goodJSON.utf8) + Data("]}".utf8)).write(to: file)
        let partly = AppSettings(file: file)
        check("one broken profile never takes the others with it", partly.values.profiles.map(\.name) == ["Work"] && partly.lostProfiles
              && FileManager.default.fileExists(atPath: folder.appendingPathComponent("settings-damaged-1.json").path))
        check("all profiles fine: nothing said", !AppSettings(file: { partly.saveNow(); return file }()).lostProfiles)
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("settings-damaged-1.json"))

        // Saving into a folder that cannot be written: said once, not lost silently.
        let locked = folder.appendingPathComponent("locked", isDirectory: true)
        try? FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        try? FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: locked.path)
        let cannot = AppSettings(file: locked.appendingPathComponent("settings.json"))
        cannot.saveNow()
        check("a save that fails is noticed", cannot.saveFailed)
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path)
        cannot.saveNow()
        check("a save that works again is noticed too", !cannot.saveFailed)

        try? FileManager.default.removeItem(at: folder.appendingPathComponent("settings-damaged-1.json"))
        let wrongWait = Data(#"{"myDock":{"realHidingBefore":{"autohide":true,"delay":1000000000}}}"#.utf8)
        try? wrongWait.write(to: file)
        check("a stored wait that would keep the Dock hidden is not put back", AppSettings(file: file).values.myDock.realHidingBefore == RealHiding(autohide: true, delay: nil))
        try? Data(count: AppSettings.maxBytes + 1).write(to: file)
        let huge = AppSettings(file: file)
        check("a huge settings file is set aside, not read", huge.isDamaged && huge.values == Preferences())
        try? FileManager.default.removeItem(at: folder.appendingPathComponent("settings-damaged-1.json"))
        try? Data("{ half a file".utf8).write(to: file)
        let damaged = AppSettings(file: file)
        check("a damaged file is kept as a copy", damaged.isDamaged && FileManager.default.fileExists(atPath: folder.appendingPathComponent("settings-damaged-1.json").path))
        Translations.use("en")
    }

    private static func realDock(_ folder: URL) {
        let domain = PreferenceDomain(name: "io.github.catelixs.dockiko.selftest")
        defer {
            for key in RealDockValues.keys + ["persistent-apps"] { domain.write(key, nil) }
            domain.sync()
            let plist = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences/\(domain.name).plist")
            try? FileManager.default.removeItem(at: plist)
        }
        domain.write("tilesize", 40)
        domain.write("orientation", "left")
        domain.write("autohide", false)
        domain.write("persistent-apps", [["tile-data": ["file-data": ["_CFURLString": "file:///System/Applications/Calendar.app/", "_CFURLStringType": 15]], "tile-type": "file-tile"],
                                         ["tile-data": [String: Any](), "tile-type": "spacer-tile"]])
        domain.sync()
        var restarts = 0
        let backup = folder.appendingPathComponent("Original Dock.plist")
        let dock = RealDock(domain: domain, backupFile: backup) { restarts += 1 }
        check("the Dock is read as it is", dock.current.size == 40 && dock.current.edge == .left && !dock.current.autohide && dock.spacers == 1)
        check("the apps of the Dock are found", domain.appsInDock == ["/System/Applications/Calendar.app"])
        check("odd Dock values stay in range", RealDockValues { $0 == "tilesize" ? 5000 : $0 == "orientation" ? "top" : nil }.size == 128
              && RealDockValues { $0 == "orientation" ? "top" : nil }.edge == .bottom)

        dock.draft.size = 64
        dock.draft.autohide = true
        check("only what changed is written", Set(dock.draft.changes(from: dock.current).keys) == ["tilesize", "autohide"])
        dock.apply()
        domain.sync()
        check("apply writes the new values and restarts once", (domain.read("tilesize") as? Int) == 64 && (domain.read("autohide") as? Bool) == true && restarts == 1)
        check("a copy of the old Dock was kept first", FileManager.default.fileExists(atPath: backup.path))
        check("nothing to apply restarts nothing", { dock.apply(); return restarts == 1 }())

        dock.addSpacer(small: true)
        check("a small space is added", dock.spacers == 2 && restarts == 2)
        dock.draft.edge = .right
        dock.apply()
        check("the copy is made only once, before the first change", {
            let old = (try? Data(contentsOf: backup)).flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] }
            return (old?["tilesize"] as? Int) == 40 && (old?["orientation"] as? String) == "left"
        }())

        dock.restoreOriginal()
        domain.sync()
        check("back to the old Dock: settings as they were", (domain.read("tilesize") as? Int) == 40 && (domain.read("orientation") as? String) == "left"
              && (domain.read("autohide") as? Bool) == false && dock.current.size == 40)
        check("back to the old Dock: only the new spaces go, apps stay", dock.spacers == 1 && domain.appsInDock == ["/System/Applications/Calendar.app"])
        check("a key that was not there before is removed again", { dock.draft.minimizeIntoApp = true; dock.apply(); dock.restoreOriginal(); domain.sync()
            return domain.read("minimize-to-application") == nil }())
        for _ in 0..<100 { dock.addSpacer(small: true) }
        check("100 clicks on Add a space stop at \(RealDock.maxSpacers)", dock.spacers == RealDock.maxSpacers)
        let before = restarts
        for _ in 0..<50 { dock.draft = dock.current; dock.draft.size = dock.current.size + 0.2; dock.apply() }
        check("50 tiny slider moves restart the Dock not once", restarts == before)
        dock.removeSpacers()
        check("all spaces can be removed", dock.spacers == 0 && domain.appsInDock.count == 1)

        let choiceStart = dock.current, choiceRestarts = restarts
        dock.use(.outOfTheWay)
        domain.sync()
        check("a ready-made choice changes the Dock with one restart, and keeps its place", (domain.read("autohide") as? Bool) == true
              && (domain.read("autohide-delay") as? Double) == 0 && dock.current.edge == choiceStart.edge && restarts == choiceRestarts + 1)
        dock.use(.outOfTheWay)
        check("the same choice again restarts nothing", restarts == choiceRestarts + 1 && !dock.hasChanges)
        dock.undoChoice()
        check("a ready-made choice can be put back", dock.current.changes(from: choiceStart).isEmpty && !dock.canUndoChoice)
        dock.use(.bigAndClear)
        dock.draft.size = 60
        dock.apply()
        check("no Put back after you changed something yourself", !dock.canUndoChoice)
        dock.myDockHides = true
        let hidden = dock.current
        dock.useWhenShown(.bigAndClear, tries: 0)
        let waited = dock.current == hidden
        dock.myDockHides = false
        dock.useWhenShown(.bigAndClear)
        check("a choice waits until the Dock of macOS is back", waited && dock.current.size == 80 && !dock.current.autohide)
        dock.myDockHides = true
        let hiddenRestarts = restarts
        dock.use(.smallAndQuick)
        check("no ready-made choice while My Dock hides the real Dock", restarts == hiddenRestarts && !dock.hasChanges)
        dock.myDockHides = false

        OpenApps.forget()
        _ = OpenApps.list
        let asked = OpenApps.asked
        for _ in 0..<1000 { _ = OpenApps.list }
        check("open apps are not asked again for every picture", OpenApps.asked <= asked + 1)
        let finder = Apps.icon("/System/Library/CoreServices/Finder.app")
        check("an icon is kept as pictures, so growing asks macOS nothing", finder.representations.count == 3 && finder.representations.allSatisfy { $0 is NSBitmapImageRep })
        // Marks and movement.
        check("every mark fits between the icon and the edge, at every size", DotStyle.allCases.allSatisfy { mark in [14.0, 20, 32, 48, 64, 96].allSatisfy { size in
            let half = mark.height(size: size) / 2, middle = mark.middle(size: size, names: false), room = mark.room(size: size)
            return room - middle - half >= 2 && middle - half >= -size * 0.09 + 2 && mark.nameGap(size: size) - mark.middle(size: size, names: true) - half >= 1
        } })
        check("every movement starts at 0 and ends at 1", MoveCurve.allCases.allSatisfy { curve in MoveSide.allCases.allSatisfy { side in
            var move = Movement(); (move.curve, move.side) = (curve, side)
            return abs(move.progress(0)) < 0.002 && abs(move.progress(1) - 1) < 0.002 && abs(move.progress(-5)) < 0.002 && (0...100).allSatisfy { abs(move.progress(Double($0) / 100)) < 1.6 }
        } })
        let oddMove = try? JSONDecoder().decode(MyDockSettings.self, from: Data(#"{"movement":{"curve":"loop","duration":1e300,"strength":-4}}"#.utf8)).movement
        check("odd movements are kept within their range", oddMove?.curve == .spring && oddMove?.duration == 2 && oddMove?.strength == 1)
        ownMarks()

        check("the window of My Dock grows in steps, never too small", MyDock.stepped(481, 120) == 600 && MyDock.stepped(480, 120) == 480)

        let quitBefore = restarts
        dock.set(.forMyDock)
        domain.sync()
        check("hiding for My Dock: auto-hide on, and a wait so long it never comes up", (domain.read("autohide") as? Bool) == true
              && (domain.read("autohide-delay") as? Double) == 1000 && (domain.read("minimize-to-application") as? Bool) == true && restarts == quitBefore + 1)
        dock.reload()
        check("the page never shows My Dock's long wait as 5 seconds", dock.current.hideDelay == 0.5 && dock.current.autohide)
        dock.myDockHides = true
        dock.draft.autohide = false
        dock.draft.hideDelay = 0.5
        dock.draft.size = 50
        dock.apply()
        domain.sync()
        check("Apply leaves My Dock's hiding alone and writes the rest", (domain.read("autohide") as? Bool) == true
              && (domain.read("autohide-delay") as? Double) == 1000 && (domain.read("tilesize") as? Int) == 50)
        dock.myDockHides = false
        domain.write("tilesize", 40)
        let quitBefore2 = restarts
        let older = try? JSONDecoder().decode(RealHiding.self, from: Data(#"{"autohide":false,"delay":0.3}"#.utf8))
        check("hiding kept by an older version leaves windows-into-app alone", older?.keepsMinimize == false && older?.autohide == false)
        check("hiding for My Dock also puts windows into their app", RealHiding.forMyDock.minimizeIntoApp == true
              && !RealHiding(autohide: true, delay: 1000, minimizeIntoApp: false, keepsMinimize: true).fits(.forMyDock)
              && RealHiding(autohide: true, delay: 1000, minimizeIntoApp: false, keepsMinimize: true).fits(RealHiding(autohide: true, delay: 1000)))
        check("a wait that long is never taken as the old one", RealHiding.forMyDock.isForMyDock && !RealHiding(autohide: true, delay: 0.5).isForMyDock)
        dock.putBack(RealHiding(autohide: false, delay: nil, minimizeIntoApp: nil, keepsMinimize: true))
        check("quitting puts the hidden Dock back, with one restart", (domain.read("autohide") as? Bool) == false
              && domain.read("autohide-delay") == nil && domain.read("minimize-to-application") == nil && restarts == quitBefore2 + 1)
        dock.putBack(RealHiding(autohide: false, delay: nil))
        check("nothing to put back restarts nothing", restarts == quitBefore2 + 1)

        // Turning "hide the real Dock" off: the way back waits a moment, and clearing "before" may not cancel it.
        let my = MyDock.shared
        var o = MyDockSettings()
        o.isOn = true
        o.hidesRealDock = true
        my.realDockPart(o)
        check("hiding the real Dock is asked", my.pendingWish == .forMyDock)
        let old = RealHiding(autohide: false, delay: 0.3)
        o.realHidingBefore = old
        o.hidesRealDock = false
        my.realDockPart(o)
        check("switched off: the real Dock is asked back as it was", my.pendingWish == old)
        o.realHidingBefore = nil
        my.realDockPart(o)
        check("clearing what was before never cancels the way back", my.pendingWish == old)
        o.hidesRealDock = true
        my.realDockPart(o)
        o.hidesRealDock = false
        my.realDockPart(o)
        check("hiding switched off quickly is cancelled", my.pendingWish == nil)
        my.quitting()

        let none = RealDock(domain: domain, backupFile: folder.appendingPathComponent("none.plist")) {}
        none.restoreOriginal()
        check("without a copy nothing is changed, and it says so", none.message != nil && (domain.read("tilesize") as? Int) == 40)
    }

    private static func match() {
        func picture(_ top: (Double, Double, Double), _ bottom: (Double, Double, Double)) -> CGImage {
            let c = CGContext(data: nil, width: 120, height: 80, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setFillColor(CGColor(srgbRed: bottom.0, green: bottom.1, blue: bottom.2, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 120, height: 40))
            c.setFillColor(CGColor(srgbRed: top.0, green: top.1, blue: top.2, alpha: 1)); c.fill(CGRect(x: 0, y: 40, width: 120, height: 40))
            return c.makeImage()!
        }
        let night = WallpaperPalette.measure(picture((0.1, 0.2, 0.7), (0.05, 0.05, 0.15)))
        let beach = WallpaperPalette.measure(picture((0.4, 0.7, 1.0), (0.98, 0.9, 0.7)))
        let grey = WallpaperPalette.measure(picture((0.5, 0.5, 0.5), (0.45, 0.45, 0.45)))
        check("the bottom of the wallpaper is measured", (night?.bottomLight ?? 1) < 0.2 && (beach?.bottomLight ?? 0) > 0.8)
        check("the strongest colour is found", night.map { abs(($0.hues.first ?? 0) - 0.64) < 0.06 } ?? false)
        check("a dark wallpaper gets a dark Dock first, a light one a light Dock", night.map { MatchedLook.idea($0, turn: 0).dark } == true && beach.map { MatchedLook.idea($0, turn: 0).dark } == false)
        check("a grey wallpaper still gets a look", grey.map { $0.hues.isEmpty && MatchedLook.idea($0, turn: 3).top != MatchedLook.idea($0, turn: 4).top } ?? false)
        check("every click shows another idea", beach.map { p in Set((0..<6).map { MatchedLook.idea(p, turn: $0).top }).count >= 4 } ?? false)
        let odd = try? JSONDecoder().decode(MatchedLook.self, from: Data(#"{"top":4294967295,"turn":-5}"#.utf8))
        check("an odd look from a file stays in range", odd?.top == 0xFFFFFF && odd?.turn == 0 && odd?.bottom == 0xFF6A3D)
        func velieko(_ json: String) -> WallpaperSource? {
            (try? JSONDecoder().decode(Velieko.self, from: Data(json.utf8)))?.source(for: "S1", resources: URL(fileURLWithPath: "/R"))
        }
        check("Velieko's own video is found", velieko(#"{"target":"desktop","mode":"video","selectedVideoID":"a","playlist":[{"id":"a","path":"/m/sea.mov","trimStart":2}]}"#)
              == .video(URL(fileURLWithPath: "/m/sea.mov"), 2, 0))
        check("Velieko's photo is a picture", velieko(#"{"target":"both","mode":"video","selectedVideoID":"a","playlist":[{"id":"a","path":"/m/sea.jpg"}]}"#) == .picture(URL(fileURLWithPath: "/m/sea.jpg")))
        check("Velieko's landscapes come from its app", velieko(#"{"target":"desktop","templateID":"aurora"}"#) == .video(URL(fileURLWithPath: "/R/LiveVideos/aurora.mp4"), 0, 0)
              && velieko(#"{"target":"desktop","templateID":"space"}"#) == .colours(["#04030F", "#140A34", "#3A1050"]))
        check("a screen without Velieko wallpaper uses the one of macOS", velieko(#"{"target":"desktop","perDisplay":true,"screenAssignments":{"S1":"off"}}"#) == nil
              && velieko(#"{"target":"lockscreen","templateID":"aurora"}"#) == nil)
        check("a gradient of Velieko gets a look", WallpaperSource.colours(["#04030F", "#140A34", "#3A1050"]).palette().map { $0.bottomLight < 0.2 } == true)
        let lost = try? JSONDecoder().decode(MyDockSettings.self, from: Data(#"{"theme":"match"}"#.utf8))
        check("the Match theme without a look falls back to Sun", lost?.theme == .sun)
    }

    private static func dockFile() {
        let old = Data(#"{"isOn":true,"bounces":false,"realAutohideBefore":false,"hidesRealDock":true,"theme":"night","iconSize":60}"#.utf8)
        let migrated = try? JSONDecoder().decode(MyDockSettings.self, from: old)
        check("settings of an older version: bouncing off stays off, the old hiding is kept",
              migrated?.openEffect == OpenEffect.none && migrated?.oldAutohideBefore == false && migrated?.theme == .night && migrated?.iconSize == 60)
        let newer = Data(#"{"bounces":false,"openEffect":"glow","realAutohideBefore":true,"realHidingBefore":{"autohide":false}}"#.utf8)
        let both = try? JSONDecoder().decode(MyDockSettings.self, from: newer)
        check("a newer choice wins over an old one", both?.openEffect == .glow && both?.oldAutohideBefore == nil && both?.realHidingBefore?.autohide == false)

        var my = MyDockSettings()
        my.entries = [.app("/System/Applications/Calendar.app"), .folder("Work", ["/System/Applications/Notes.app"])]
        my.theme = .night
        my.iconSize = 60
        let data = (try? DockFile(my).data()) ?? Data()
        var back = MyDockSettings()
        if let file = try? DockFile.read(data) { file.apply(to: &back) }
        check("a saved Dock comes back the same", back.entries.map(\.path) == my.entries.map(\.path) && back.entries[1].apps == my.entries[1].apps
              && back.theme == .night && back.iconSize == 60 && back.entries[0].id != my.entries[0].id)
        check("own colours: dark ones get light text, light ones dark text", MatchedLook.own(top: 0x101830, bottom: 0x203050).dark && !MatchedLook.own(top: 0xFFF4D0, bottom: 0xFFD080).dark)
        var ownDock = MyDockSettings()
        ownDock.theme = .own
        ownDock.own = .own(top: 0x224466, bottom: 0x113355)
        ownDock.autoHides = true
        var ownBack = MyDockSettings()
        if let file = try? DockFile.read((try? DockFile(ownDock).data()) ?? Data()) { file.apply(to: &ownBack) }
        check("own colours and hiding by itself travel in a Dock file", ownBack.theme == .own && ownBack.own.top == 0x224466 && ownBack.autoHides)
        var twice = MyDockSettings()
        twice.entries = [.app("/System/Applications/Notes.app"), .app("/System/Applications/Notes.app"),
                         .folder("Work", ["/System/Applications/Chess.app", "/System/Applications/Chess.app"])]
        var twiceBack = MyDockSettings()
        if let file = try? DockFile.read((try? DockFile(twice).data()) ?? Data()) { file.apply(to: &twiceBack) }
        check("an app twice in a Dock file comes in once, also in a folder", twiceBack.entries.count == 2 && twiceBack.entries[1].apps == ["/System/Applications/Chess.app"])
        check("a file that is no Dock is refused", (try? DockFile.read(Data("{\"kind\":\"other\"}".utf8))) == nil && (try? DockFile.read(Data("nonsense".utf8))) == nil)
        check("a huge file is refused", (try? DockFile.read(Data(count: DockFile.maxBytes + 1))) == nil)
        let odd = Data(#"{"kind":"Dockiko Dock","entries":[{"name":"x","path":"/bin/rm"},{"name":"y","path":"/Applications/Safari.app"}],"theme":"match","iconSize":5000}"#.utf8)
        var oddBack = MyDockSettings()
        if let file = try? DockFile.read(odd) { file.apply(to: &oddBack) }
        let many = #"{"kind":"Dockiko Dock","entries":["# + (0..<10_000).map { #"{"name":"S","path":"/Applications/S\#($0).app"}"# }.joined(separator: ",") + "]}"
        var manyBack = MyDockSettings()
        let manyStart = Date()
        if let file = try? DockFile.read(Data(many.utf8)) { file.apply(to: &manyBack) }
        check("a Dock file with 10,000 apps stops at 200, quickly", manyBack.entries.count == 200 && Date().timeIntervalSince(manyStart) < 1)
        check("only apps come in, odd values stay in range", oddBack.entries.count == 1 && oddBack.entries[0].path == "/Applications/Safari.app"
              && oddBack.theme == .glass && oddBack.iconSize == MyDockSettings.sizes.upperBound)
    }

    private static func search() {
        let apps = ["/Applications/Safari.app", "/Applications/Photo Booth.app", "/Applications/Final Cut Pro.app", "/Applications/Messages.app", "/Applications/Mail.app"].map { path -> AppIndex.App in
            let name = (path as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: "")
            return AppIndex.App(name: name, path: path, lower: name.lowercased(), initials: String(name.split(separator: " ").compactMap(\.first)).lowercased())
        }
        let mixed = [SearchResult(id: "a1", kind: .app, title: "A1"), SearchResult(id: "x1", kind: .action, title: "X1"),
                     SearchResult(id: "a2", kind: .app, title: "A2"), SearchResult(id: "x2", kind: .action, title: "X2")]
        let shown = Search.inShownOrder(mixed)
        check("the arrows walk in the order the groups are shown", shown.map(\.id) == ["x1", "x2", "a1", "a2"] || shown.map(\.id) == ["a1", "a2", "x1", "x2"])
        let kinds = shown.map(\.kind)
        check("every group stays together, in the order of the screen", kinds == kinds.sorted())
        func titles(_ text: String, recent: [String] = []) -> [String] {
            Search.results(for: text, apps: apps, actions: [], recent: recent, dutch: false).map(\.title)
        }
        check("the start of a name comes first", titles("ma").first == "Mail")
        check("the start of a word is found", titles("booth") == ["Photo Booth"])
        check("first letters are found", titles("fcp") == ["Final Cut Pro"])
        check("apps you opened lately come first", titles("m", recent: ["/Applications/Messages.app"]).first == "Messages")
        check("a sum shows its answer first", titles("2+2").first == "= 4")
        check("nothing matches nothing", titles("zzzz").isEmpty)
        let many = (0..<50).map { DockTile(id: "\($0)", name: "App") }
        check("My Dock makes its icons smaller when there are many apps", MyDock.fitted(tiles: many, size: 48, room: 1400) < 48
              && MyDock.barLength(tiles: many, size: MyDock.fitted(tiles: many, size: 48, room: 1400)) <= 1400
              && MyDock.fitted(tiles: Array(many.prefix(5)), size: 48, room: 1400) == 48)
        let lots = (0..<5000).map { AppIndex.App(name: "App \($0)", path: "/A/App \($0).app", lower: "app \($0)", initials: "a\($0 % 10)") }
        let start = Date()
        let found = Search.results(for: "app 12", apps: lots, actions: [], recent: [], dutch: false)
        check("5000 apps are searched quickly, and at most 8 shown", Date().timeIntervalSince(start) < 0.5 && found.count == 8)
        let page = String(repeating: "1+", count: 100_000) + "1"
        let pageStart = Date()
        check("a whole page pasted in does no harm", Calculator.evaluate(page) == nil && Search.results(for: page, apps: lots, actions: [], recent: [], dutch: false).isEmpty
              && Date().timeIntervalSince(pageStart) < 1)
        check("every shortcut is different", Set(HotKeyChoice.allCases.map(\.modifiers)).count == HotKeyChoice.allCases.count)
        check("the apps on this Mac are found", AppIndex.read().contains { $0.name == "Finder" })
    }

    /// More to change, spaces and labels, ready-made and own looks, and a Dock on every screen.
    private static func customise() {
        let settings = AppSettings.shared, kept = settings.values
        defer { settings.change { $0 = kept } }
        // Odd values in a file are brought back within their range; a broken number gives the default.
        let odd = #"{"opacity": 0.01, "roundness": 99, "spacing": -3, "shadow": 1e9, "border": -1, "borderColour": 4294967295, "dots": "stars"}"#
        let read = try? JSONDecoder().decode(MyDockSettings.self, from: Data(odd.utf8))
        let r = read ?? MyDockSettings()
        let inRange: Bool = read != nil && r.opacity == MyDockSettings.opacities.lowerBound && r.roundness == MyDockSettings.roundnesses.upperBound
            && r.spacing == MyDockSettings.spacings.lowerBound && r.shadow == MyDockSettings.shadows.upperBound
        check("odd look values are kept within their range", inRange && r.border == 0 && r.borderColour == 0xFFFFFF && r.dots == .glow)
        let plain = (try? JSONDecoder().decode(MyDockSettings.self, from: Data(#"{"isOn": true}"#.utf8))) ?? MyDockSettings()
        let normalShape: Bool = plain.opacity == 1 && plain.roundness == 1 && plain.spacing == 0.18 && plain.shadow == 1
        check("old settings get the normal look", plain.isOn && normalShape && plain.blur && plain.border == 1 && !plain.showsNames && !plain.everyScreen)
        // Spaces and labels.
        let spaceJSON = #"{"name": "x", "path": "/Applications/Evil.app", "apps": ["/A.app"], "space": "space"}"#
        let space = try? JSONDecoder().decode(DockEntry.self, from: Data(spaceJSON.utf8))
        check("a space is never an app or a folder at the same time", space?.path == nil && space?.apps.isEmpty == true && space?.name == "" && space?.isFolder == false)
        let label = try? JSONDecoder().decode(DockEntry.self, from: Data(("{\"name\": \"" + String(repeating: "W", count: 80) + "\", \"space\": \"label\"}").utf8))
        check("a label keeps a short name", label?.space == .label && label?.name.count == 30)
        let tiles = [DockTile(id: "a", name: "A"), DockTile(id: "s", entry: .spacer(.space), name: ""), DockTile(id: "l", entry: .spacer(.line), name: ""),
                     DockTile(id: "t", entry: .spacer(.label, "Work"), name: "")]
        let length = MyDock.barLength(tiles: tiles, size: 40, spacing: 0.2)
        check("a space is half an icon, a line thin, a label as wide as its name", DockRuler(size: 40).length(of: tiles[1]) == 20 && DockRuler(size: 40).length(of: tiles[2]) == 2
              && DockRuler(size: 40).length(of: tiles[3]) >= 20 && DockRuler(size: 40).length(of: tiles[3]) <= 160 && length > 40 + 20 + 2)
        check("a very long label never makes the bar endless", MyDock.labelWidth(String(repeating: "W", count: 500), size: 40) == 160)
        check("more room between icons makes the bar longer", MyDock.barLength(tiles: tiles, size: 40, spacing: 0.5) > length)
        settings.change { $0.myDock.entries = [.app("/System/Applications/Notes.app")] }
        MyDock.shared.addSpace(.label, name: "Work")
        MyDock.shared.addSpace(.line)
        let file = try? DockFile.read(DockFile(settings.values.myDock).data())
        var back = MyDockSettings()
        file?.apply(to: &back)
        check("spaces and labels go along in a Dock file and a profile", back.entries.map(\.space) == [nil, .label, .line] && back.entries[1].name == "Work")
        // Looks.
        check("ready-made looks have their own names and ids", Set(DockLook.builtIn.map(\.id)).count == DockLook.builtIn.count && DockLook.builtIn.allSatisfy { !$0.title.isEmpty })
        let candy = DockLook.builtIn.first { $0.id == "candy" }!
        candy.use()
        check("a ready-made look changes the look, not the apps or the size", candy.isUsed(by: settings.values.myDock) && settings.values.myDock.entries.count == 3
              && settings.values.myDock.theme == .own && settings.values.myDock.iconSize == kept.myDock.iconSize)
        settings.change { $0.myDock.spacing = 0.33; $0.myDock.borderColour = 0x123456 }
        settings.change { DockLook.saveCurrent("Mine", in: &$0) }
        let mine = settings.values.myLooks.first
        check("your own look is kept with all its settings", mine?.title == "Mine" && mine?.spacing == 0.33 && mine?.borderColour == 0x123456 && mine?.isOwn == true)
        DockLook.builtIn[0].use()
        mine?.use()
        check("and comes back with one click", settings.values.myDock.spacing == 0.33 && settings.values.myDock.theme == .own)
        settings.change { for n in 0..<30 { DockLook.saveCurrent("L\(n)", in: &$0) } }
        check("at most \(DockLook.maxOwn) own looks", settings.values.myLooks.count == DockLook.maxOwn)
        settings.change { $0.myDock.match = MatchedLook(top: 0x112233, bottom: 0x445566, dark: true); $0.myDock.theme = .match; $0.myLooks = [] }
        settings.change { DockLook.saveCurrent("From match", in: &$0) }
        check("a look from a match keeps its colours", settings.values.myLooks.first?.theme == .own && settings.values.myLooks.first?.own?.top == 0x112233)
        let damaged = #"{"myLooks": [{"id": "x", "title": "Ok", "theme": "night"}, {"title": 5}, {"id": "y", "theme": "match"}]}"#
        let prefs = try? JSONDecoder().decode(Preferences.self, from: Data(damaged.utf8))
        check("a damaged own look never takes the others with it", prefs?.myLooks.count == 3 && prefs?.myLooks[0].theme == .night && prefs?.myLooks[2].theme == .glass)
        settings.change { $0.myDock.borderColour = 0x123456; $0.myDock.opacity = 0.4; DockLook.mac.apply(to: &$0.myDock) }
        let my = settings.values.myDock
        check("Back to normal looks like macOS, with the finer settings put back", DockLook.mac.isUsed(by: my) && my.opacity == 1 && my.borderColour == nil)
        // The start for someone new, and what stays for who already has Dockiko.
        var dock = RealDockValues(), begun = MyDockSettings()
        (dock.size, dock.edge, dock.magnifies) = (57, .left, true)
        DockLook.start(&begun, like: dock)
        check("someone new starts with glass, as big and at the same side as the real Dock", begun.theme == .glass && begun.glass == .real && begun.iconSize == 57 && begun.edge == .left && begun.magnifies && !begun.isOn)
        dock.size = 16
        DockLook.start(&begun, like: dock)
        check("a tiny real Dock gives the smallest My Dock", begun.iconSize == MyDockSettings.sizes.lowerBound)
        let before = try? JSONDecoder().decode(MyDockSettings.self, from: Data(#"{"isOn":true,"theme":"glass"}"#.utf8))
        let strange = try? JSONDecoder().decode(MyDockSettings.self, from: Data(#"{"theme":"glass","glass":"jelly","glassTint":4294967295}"#.utf8))
        check("who already had Glass keeps the soft blur", before?.theme == .glass && before?.glass == .blur)
        check("a kind of glass that does not exist is the soft blur", strange?.glass == .blur && strange?.glassTint == 0xFFFFFF)
        begun.glassTint = 0x3366FF
        var shared = MyDockSettings()
        DockFile(begun).apply(to: &shared)
        check("a Dock file and a look keep the glass and its colour", shared.glass == .real && shared.glassTint == 0x3366FF && DockLook(saving: begun, title: "x").isUsed(by: begun))
        // Every screen.
        settings.change { $0.myDock.everyScreen = true }
        check("on every screen, every screen gets a My Dock", MyDock.shared.screensInUse.count == NSScreen.screens.count)
        settings.change { $0.myDock.everyScreen = false }
        check("otherwise one", MyDock.shared.screensInUse.count == min(1, NSScreen.screens.count))
    }

    /// Lock, calm mode, folder icons, the My Dock shortcut, looks in a file, backups and searching the settings.
    private static func smallThings(_ folder: URL) {
        let settings = AppSettings.shared, my = MyDock.shared, kept = settings.values
        defer { settings.change { $0 = kept } }
        settings.change { $0.myDock.entries = [.app("/System/Applications/Notes.app")]; $0.dockLocked = true }
        my.drop([URL(fileURLWithPath: "/System/Applications/Chess.app")], on: "/System/Applications/Notes.app")
        check("a locked My Dock keeps no app dropped on it", settings.values.myDock.entries.count == 1 && my.isLocked)
        settings.change { $0.dockLocked = false; $0.calm = true }
        my.play(.glow, on: "x")
        check("calm mode plays no open effect", my.moving == nil)
        settings.change { $0.calm = false }
        let keys = MyDockKey.allCases.compactMap(\.key).map { "\($0.code)-\($0.modifiers)" }
        check("every My Dock shortcut is different and starts off", Set(keys).count == keys.count && Preferences().myDockKey == .off)
        // Looks in a file.
        let look = DockLook.builtIn[2]
        let data = try? JSONEncoder().encode(LooksFile(looks: [look, look]))
        check("a looks file comes back", data.flatMap(LooksFile.read)?.count == 2)
        check("a file that holds no looks is refused", LooksFile.read(Data(#"{"kind": "Dockiko Dock", "looks": []}"#.utf8)) == nil
              && LooksFile.read(Data(repeating: 32, count: LooksFile.maxBytes + 1)) == nil)
        var prefs = Preferences()
        let added = LooksFile.merge(Array(repeating: look, count: 20), into: &prefs)
        check("imported looks get their own id and stop at \(DockLook.maxOwn)", added == DockLook.maxOwn && Set(prefs.myLooks.map(\.id)).count == DockLook.maxOwn
              && prefs.myLooks.allSatisfy(\.isOwn))
        // Backups.
        let backups = folder.appendingPathComponent("Backups-test"), file = folder.appendingPathComponent("backup-source.json")
        var saved = Preferences()
        saved.myDock.theme = .night
        try? JSONEncoder().encode(saved).write(to: file)
        let day = 86400.0
        for n in 0..<10 { Backups.makeIfNeeded(from: file, in: backups, now: Date(timeIntervalSince1970: 1_800_000_000 + Double(n) * day)) }
        Backups.makeIfNeeded(from: file, in: backups, now: Date(timeIntervalSince1970: 1_800_000_000 + 9 * day + 60))
        let list = Backups.list(in: backups)
        check("one backup a day, the last \(Backups.keep) stay", list.count == Backups.keep && list.first?.url.lastPathComponent == Backups.name(for: Date(timeIntervalSince1970: 1_800_000_000 + 9 * day)))
        try? Data("{broken".utf8).write(to: file)
        Backups.makeIfNeeded(from: file, in: backups, now: Date(timeIntervalSince1970: 1_800_000_000 + 20 * day))
        check("a damaged settings file is never kept as a backup", Backups.list(in: backups).count == Backups.keep)
        var now = Preferences()
        now.knowsBasics = true
        now.myDock.realHidingBefore = RealHiding(autohide: false, delay: 0.5)
        if let old = list.first.flatMap({ Backups.read($0.url) }) { Backups.restore(old, into: &now) }
        check("putting a backup back keeps how the real Dock was, and the welcome stays seen", now.myDock.theme == .night && now.knowsBasics
              && now.myDock.realHidingBefore == RealHiding(autohide: false, delay: 0.5))
        // Searching the settings.
        check("searching the settings finds the right place", SettingsPlace.find("shadow").first?.id == "shadow" && SettingsPlace.find("backup").first?.id == "backups"
              && SettingsPlace.find("hiding").first?.id == "hiding" && SettingsPlace.find("zzzz").isEmpty && SettingsPlace.find("   ").isEmpty)
        check("every place in the settings opens a part that exists", SettingsPlace.all.allSatisfy { place in
            place.section.map { place.tab.sections.contains($0) } ?? (place.tab.sections.isEmpty || ["profiles", "old"].contains(place.id))
        })
        check("a setting that may not be there has one that is, in the same part", SettingsPlace.all.allSatisfy { place in
            place.near.map { near in SettingsPlace.all.contains { $0.title == near && $0.near == nil && $0.section == place.section && $0.tab == place.tab } } ?? true
        })
        check("another page starts with its first part", { let state = ViewState(); state.show(.myDock, .apps); let apps = state.section
            state.tab = .realDock; let first = state.section; state.show(.realDock, .apps); return apps == .apps && first == .size && state.section == .size }())
        check("a number typed with a comma, a point or its unit is read", NumberText.read("0,5", in: 0...2, decimals: 1) == 0.5
              && NumberText.read(" 0.5 s", in: 0...2, decimals: 1) == 0.5 && NumberText.read("44 pt", in: 32...96, decimals: 0) == 44 && NumberText.read("44,6", in: 32...96, decimals: 0) == 45)
        check("a number out of range becomes the nearest one", NumberText.read("5000", in: 32...96, decimals: 0) == 96 && NumberText.read("-3", in: 32...96, decimals: 0) == 32)
        check("no number changes nothing", ["", "abc", "nan", "inf", "1.2.3", "--4", "😀", "٤٤"].allSatisfy { NumberText.read($0, in: 0...100, decimals: 1) == nil })
        check("a very long number does no harm", NumberText.read(String(repeating: "9", count: 100_000), in: 0...100, decimals: 0) == 100)
        check("every place in the settings is different", Set(SettingsPlace.all.map(\.id)).count == SettingsPlace.all.count)
        // The window was put in parts: a word must bring you to the part that has the setting now.
        let homes: [(String, String)] = [("size", "iconsize"), ("grootte", "iconsize"), ("namen", "names"), ("puntje", "marks"), ("gif", "marks"), ("doorzichtig", "opacity"), ("schaduw", "shadow"),
                                         ("hoek", "round"), ("glas", "glass"), ("plek", "place"), ("muis", "mouse"), ("beweging", "movement"), ("duur", "duration"), ("stuiteren", "open"),
                                         ("sneltoets", "key"), ("vergrendel", "lock"), ("profiel", "profiles"), ("toevoegen", "edit")]
        let wrong = homes.filter { word, home in SettingsPlace.find(word).first { $0.tab == .myDock }?.id != home }
        if !wrong.isEmpty { print("       wrong: \(wrong)") }
        check("searching brings you to the setting itself", wrong.isEmpty)
        let typed = ["drag": "edit", "slepen": "edit", "change icon": "edit", "groups": "edit", "transparency": "opacity", "themes": "theme", "colors": "theme", "kleuren": "theme", "animations": "movement",
                     "hide dock": "hide", "icon size": "iconsize", "dock size": "iconsize", "restart": "login", "rounded": "round", "schaduwen": "shadow", "wallpapers": "match", "thema's": "theme"]
        let missed = typed.filter { word, home in SettingsPlace.find(word).first?.id != home }
        check("other forms and more words find it too \(missed.map { "\($0.key): \(SettingsPlace.find($0.key).first?.id ?? "nothing")" })", missed.isEmpty)
        check("other words are not the same word", !SettingsPlace.isSameWord("backup", "background") && !SettingsPlace.isSameWord("hide", "hiding") && SettingsPlace.find("hide pizza").isEmpty)
        check("a whole page typed in does no harm", SettingsPlace.find(String(repeating: "a", count: 100_000)).isEmpty)
    }

    /// Undo: what comes back, what stays, and what is one step.
    private static func undoing() {
        var now = Preferences(), history = SettingsHistory(), time = 0.0
        func change(_ key: AnyKeyPath?, after wait: Double, _ body: (inout Preferences) -> Void) {
            let before = now
            time += wait
            body(&now)
            history.note(key, from: before, to: now, at: time)
        }
        check("nothing to undo at the start", !history.canUndo && history.undo(now) == nil)
        let start = now
        for n in 1...30 { change(\Preferences.myDock.iconSize, after: 0.02) { $0.myDock.iconSize = 40 + Double(n) } }
        now = history.undo(now) ?? now
        check("a slider that moves is one step", now == start && !history.canUndo && history.canRedo)
        now = history.redo(now) ?? now
        check("redo brings it back", now.myDock.iconSize == 70 && history.canUndo && !history.canRedo)
        change(\Preferences.myDock.iconSize, after: 5) { $0.myDock.iconSize = 50 }
        change(\Preferences.myDock.shadow, after: 0.1) { $0.myDock.shadow = 0 }
        now = history.undo(now) ?? now
        check("another setting is a step of its own", now.myDock.shadow == 1 && now.myDock.iconSize == 50)
        now = history.undo(now) ?? now
        check("the same slider later is a new step", now.myDock.iconSize == 70)
        change(nil, after: 0.1) { DockLook.builtIn[5].apply(to: &$0.myDock) }
        change(nil, after: 0.1) { DockLook.builtIn[6].apply(to: &$0.myDock) }
        now = history.undo(now) ?? now
        check("two quick clicks are two steps", DockLook.builtIn[5].isUsed(by: now.myDock))
        // Something changes by itself meanwhile: that stays.
        change(nil, after: 1) { $0.myDock.theme = .night; $0.myDock.hidesRealDock = true }
        history.close()
        now.myDock.realHidingBefore = RealHiding(autohide: false, delay: 0.5)
        now.search.recent = ["/a.app"]
        now.checksForUpdates = false
        now = history.undo(now) ?? now
        check("undo only touches what that step changed", now.myDock.theme == DockLook.builtIn[5].theme && !now.myDock.hidesRealDock
              && now.myDock.realHidingBefore == RealHiding(autohide: false, delay: 0.5) && now.search.recent == ["/a.app"] && !now.checksForUpdates)
        change(nil, after: 1) { $0.myDock.entries = [.app("/A.app"), .trash, .folder("F", ["/B.app"])] }
        let filled = now
        change(nil, after: 1) { $0.myDock.entries.remove(at: 2); $0.myDock.glassTint = 0xFF0000; $0.myDock.screen = "x" }
        now = history.undo(now) ?? now
        check("a removed folder comes back with its apps, and a value that was not there goes", now == filled)
        change(nil, after: 1) { Profiles.add("One", in: &$0) }
        change(nil, after: 1) { Profiles.add("Two", in: &$0) }
        let two = now
        now = history.undo(now) ?? now
        check("undo of a new profile keeps the other one", now.profiles.map(\.name) == ["One"] && now.activeProfile == now.profiles.first?.id)
        now = history.redo(now) ?? now
        check("and redo brings it back", now == two)
        for n in 0..<200 { change(nil, after: 1) { $0.myDock.iconSize = 32 + Double(n % 60) } }
        var steps = 0
        while let back = history.undo(now) { now = back; steps += 1 }
        check("at most 50 steps are kept", steps == SettingsHistory.maxSteps && !history.canUndo)
        let settings = AppSettings(file: FileManager.default.temporaryDirectory.appendingPathComponent("Dockiko undo test \(UUID().uuidString).json"))
        settings.change { $0.calm = true }
        settings.changeQuietly { $0.autoProfiles = true }
        settings.undo()
        check("what Dockiko changes by itself is no step", !settings.values.calm && settings.values.autoProfiles && !settings.canUndo && settings.canRedo)
        var my = MyDockSettings()
        my.theme = .night
        Trying.shared.enter(.init(id: "a", text: "", show: .look) { $0.theme = .glass })
        let shown = Trying.shared.shown(my)
        Trying.shared.leave("b")
        let stays = Trying.shared.offer != nil
        Trying.shared.leave("a")
        check("a choice under the mouse is only shown, never kept", shown.theme == .glass && my.theme == .night && stays && Trying.shared.shown(my) == my)
    }

    /// Favourite folders, recent files and profiles that switch by themselves.
    /// Ideas of a tester: fun marks, effects under the mouse, the Trash, tidying up, and Ikooniko.
    private static func testerIdeas() {
        let decoder = JSONDecoder()
        // Marks and effects: an old file keeps its dot; "nothing" under the mouse is the switch off.
        let old = (try? decoder.decode(MyDockSettings.self, from: Data(#"{"dots": "dot", "magnifies": true}"#.utf8))) ?? MyDockSettings()
        check("an old dot stays a dot", old.dots == .dot && old.hover == .magnify)
        check("a new My Dock gets the soft light", MyDockSettings().dots == .glow)
        let none = (try? decoder.decode(MyDockSettings.self, from: Data(#"{"hover": "none"}"#.utf8))) ?? MyDockSettings()
        check("nothing under the mouse stored means off", !none.magnifies && none.hover == .magnify && none.underMouse == .none)
        var my = MyDockSettings()
        my.underMouse = .wave
        let wave = my.magnifies && my.hover == .wave
        my.underMouse = .none
        check("choosing an effect under the mouse turns it on, Nothing turns it off", wave && !my.magnifies && my.hover == .wave)
        let far = HoverEffect.allCases.allSatisfy { effect in let p = effect.pose(distance: 5); return p.scale == 1 && p.motion == TileMotion() }
        check("icons far from the mouse stay as they are", far)
        check("only bigger changes the room an icon takes", HoverEffect.allCases.filter { $0.pose(distance: 0).scale != 1 } == [.magnify])
        let looks = DockLook.builtIn
        check("the ready-made looks have marks of their own", Set(looks.map(\.dots)).count >= 5)
        var looked = MyDockSettings()
        looks.first { $0.id == "candy" }?.apply(to: &looked)
        check("a look brings its mark and its effect", looked.dots == .heart && looked.hover == .tilt)

        // The Trash: one, and nothing else in it; a Dock file keeps it once.
        let odd = #"{"isTrash": true, "name": "x", "path": "/Applications/Safari.app", "apps": ["/a.app"]}"#
        let trash = try? decoder.decode(DockEntry.self, from: Data(odd.utf8))
        check("the Trash is only the Trash", trash?.isTrash == true && trash?.path == nil && trash?.apps.isEmpty == true && trash?.isFolder == false)
        var file = DockFile(MyDockSettings())
        file.entries = [.trash, .app("/System/Applications/Calculator.app"), .trash]
        var applied = MyDockSettings()
        file.apply(to: &applied)
        check("a Dock file brings the Trash in once", applied.entries.filter(\.isTrash).count == 1 && applied.entries.count == 2)
        let home = FileManager.default.homeDirectoryForCurrentUser
        check("the Trash never takes a disk, the home folder or macOS", !Trash.mayThrowAway(URL(fileURLWithPath: "/")) && !Trash.mayThrowAway(home)
              && !Trash.mayThrowAway(URL(fileURLWithPath: "/System/Applications/Calculator.app")) && !Trash.mayThrowAway(URL(fileURLWithPath: "/Applications")))

        // Tidy up: Finder first, groups with their name, folders after, the Trash last; what is not kept goes.
        let finder = DockEntry.app(Tidy.finder), mail = DockEntry(name: "Mail", path: "/m.app"), safari = DockEntry(name: "Safari", path: "/s.app")
        let chess = DockEntry(name: "Chess", path: "/c.app"), notes = DockEntry(name: "Notes", path: "/n.app"), music = DockEntry(name: "Music", path: "/mu.app")
        let folder = DockEntry.folder("Work"), bin = DockEntry.trash, gap = DockEntry.spacer(.space)
        let kinds: [String: AppKind] = ["/m.app": .contact, "/s.app": .internet, "/c.app": .fun, "/n.app": .work, "/mu.app": .fun]
        let messy = [bin, chess, gap, mail, folder, safari, finder, music, notes]
        let all = Set(messy.map(\.id))
        let tidy = Tidy.tidied(messy, keep: all, order: .kinds) { kinds[$0] ?? .other }
        let titles = tidy.map { $0.space == .label ? "#" + $0.name : $0.space != nil ? "_" : $0.title }
        let want = [finder.name, "#" + AppKind.internet.title, "Safari", "#" + AppKind.contact.title, "Mail", "#" + AppKind.work.title, "Notes",
                    "#" + AppKind.fun.title, "Chess", "Music", "#" + L("Folders"), "Work", L("Trash")]
        check("tidy up by kind puts everything in its group", titles == want)
        let quiet = Tidy.tidied(messy, keep: all.subtracting([music.id, finder.id]), order: .kindsQuiet) { kinds[$0] ?? .other }
        check("tidy up quietly puts thin lines between the groups, and what is not kept goes", quiet.first?.title == "Safari"
              && quiet.filter { $0.space == .line }.count == 4 && !quiet.contains { $0.space == .label || $0.space == .space }
              && !quiet.contains { $0.id == music.id || $0.id == finder.id } && quiet.last?.isTrash == true)
        let named = Tidy.tidied(messy, keep: all, order: .name) { kinds[$0] ?? .other }.filter { $0.path != nil }.map(\.title)
        check("tidy up by name: Finder first, then A to Z", named == [finder.name, "Chess", "Mail", "Music", "Notes", "Safari"])
        let many = (0..<300).map { DockEntry(name: "A\($0)", path: "/a\($0).app") }
        check("tidying never makes a Dock longer than fits",
              Tidy.tidied(many, keep: Set(many.map(\.id)), order: .kinds) { _ in .other }.count == MyDockSettings.maxEntries)
        check("kinds come from what an app says about itself", AppKind.of(id: "x.y", category: "public.app-category.developer-tools") == .tools
              && AppKind.of(id: "x.y", category: "public.app-category.puzzle-games") == .fun && AppKind.of(id: "com.apple.Safari", category: "") == .internet
              && AppKind.of(id: "x.y", category: "") == .other)

        // Put back after tidying: only while My Dock is still as tidying made it.
        let keptPrefs = AppSettings.shared.values
        func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
        // Asked from the search bar before My Dock was ever on: the apps of the real Dock are there to tick, and My Dock stays off.
        AppSettings.shared.change { $0.myDock = MyDockSettings() }
        MyDock.readyToTidy()
        check("tidying before My Dock was ever on starts with the apps of the real Dock",
              AppSettings.shared.values.myDock.isFilled && !AppSettings.shared.values.myDock.isOn && !AppSettings.shared.values.myDock.entries.isEmpty)
        // Emptied by hand: it stays empty, and there is nothing to tidy.
        AppSettings.shared.change { $0.myDock.entries = [] }
        check("an emptied My Dock is not filled again to tidy it", !MyDock.readyToTidy() && AppSettings.shared.values.myDock.entries.isEmpty)
        AppSettings.shared.change { $0.myDock.entries = [chess, finder, mail] }
        settle()
        MyDock.shared.tidy(keep: [chess.id, finder.id, mail.id], order: .name)
        settle()
        let tidiedOnce = AppSettings.shared.values.myDock.entries.first?.path == Tidy.finder && MyDock.shared.canUndoTidy
        MyDock.shared.undoTidy()
        settle()
        check("tidying can be put back", tidiedOnce && AppSettings.shared.values.myDock.entries == [chess, finder, mail])
        MyDock.shared.tidy(keep: [chess.id, finder.id, mail.id], order: .name)
        settle()
        AppSettings.shared.change { $0.myDock.entries.append(notes) }
        settle()
        check("after another change, put back is no longer offered", !MyDock.shared.canUndoTidy)
        AppSettings.shared.change { $0 = keptPrefs }
        settle()

        // A Dock file from someone else brings no folders of the Mac and no made-up app names.
        var made = DockFile(MyDockSettings())
        made.entries = [.place(home.path), DockEntry(name: "Safari", path: "/System/Applications/Calculator.app")]
        let outside = made.fromOutside
        check("a Dock file from outside brings no folder of the Mac", !outside.entries.contains { $0.place != nil })
        check("a Dock file from outside cannot rename an app", outside.entries.first?.name == Apps.name(of: "/System/Applications/Calculator.app"))

        // Break (30 Dec): other spellings and other doors.
        let user = home.path
        let sneaky = [user.lowercased(), user.uppercased(), user + "/", user + "/.", "/system/Applications/Calculator.app", "/SYSTEM/Library",
                      "/System", "/applications", "/library", "/users", "/Users/../Users/" + (user as NSString).lastPathComponent]
        let refused = sneaky.filter { !Trash.mayThrowAway(URL(fileURLWithPath: $0)) }
        check("the Trash refuses other spellings of the home folder and macOS", refused.count == sneaky.count)
        if refused.count != sneaky.count { print("       let through: \(Set(sneaky).subtracting(refused).sorted())") }
        let injections = ["public.text\" || kMDItemFSName == \"*", "a b", "public.text)", "x\u{0}y", "pub*", String(repeating: "a", count: 300)]
        check("no kind name can change the question to Spotlight", injections.allSatisfy { !RecentFiles.isSafeType($0) } && RecentFiles.isSafeType("public.plain-text"))
        let trick = #"{"kind": "Dockiko Dock", "entries": [{"name": "Werk", "apps": ["/Applications/Safari.app"], "place": "/Users"}, {"name": "x", "place": "relative/path"}, {"name": "Safari", "path": "/tmp/../Applications/Fake.app/"}, {"isTrash": true, "place": "/tmp"}]}"#
        let tricked = (try? DockFile.read(Data(trick.utf8)))?.fromOutside
        var landed = MyDockSettings()
        tricked?.apply(to: &landed)
        check("a made-up Dock file brings no folder of the Mac by any door", tricked != nil && !landed.entries.contains { $0.place != nil })
        check("a made-up Dock file cannot name an app Safari", !landed.entries.contains { $0.path != nil && $0.name == "Safari" })

        // Ikooniko: only an app of its own, and only when Ikooniko says it can.
        check("Ikooniko is never asked about apps of macOS itself", !IkoonikoLink.canChange("/System/Applications/Calculator.app"))
        check("Ikooniko's features are read from its answer", IkoonikoLink.features(in: ["features": "status,style, open-app"]).contains("open-app")
              && IkoonikoLink.features(in: nil).isEmpty)
        check("a test copy never opens Ikooniko", !IkoonikoLink.isInstalled)
        check("a feature that only looks like open-app does not count", !IkoonikoLink.features(in: ["features": "open-apps,xopen-app,OPEN-APP"]).contains(IkoonikoLink.Wish.app("a.b").feature)
              && !IkoonikoLink.features(in: ["features": 42]).contains(IkoonikoLink.Wish.app("a.b").feature))
    }

    /// The folders of the groups: safe names, no links, the icon goes along, and nothing goes that may still be needed.
    private static func groupFolders(_ folder: URL) {
        let files = FileManager.default, root = folder.appendingPathComponent("Groups test", isDirectory: true)
        let store = GroupFolders(root: root), id = UUID()
        func names(_ id: UUID) -> [String] { ((try? files.contentsOfDirectory(atPath: root.appendingPathComponent(id.uuidString).path)) ?? []).sorted() }

        let odd = ["../../x", "/etc", "a:b/c", ".hidden", "...", "", "  ", "a\nb\u{0}c", "Icon\r", String(repeating: "é", count: 500),
                   String(repeating: "👨‍👩‍👧‍👦", count: 80), "e" + String(repeating: "\u{301}", count: 900), "Werk 🎉"]
        let safe = odd.map(GroupFolders.safeName)
        check("the folder of a group always has a safe name", safe.allSatisfy { name in
            !name.isEmpty && !name.hasPrefix(".") && !name.contains("/") && !name.contains(":") && name.count <= 60
                && name.decomposedStringWithCanonicalMapping.utf8.count <= 240 && !name.unicodeScalars.contains { $0.value < 32 }
        } && GroupFolders.safeName("") == L("Group") && GroupFolders.safeName("Werk 🎉") == "Werk 🎉")
        check("a folder can really be made for every odd name", odd.allSatisfy { name in
            let made = store.keep(UUID(), name: name)
            return made != nil && made!.deletingLastPathComponent().deletingLastPathComponent().path == root.path && files.fileExists(atPath: made!.path)
        })

        let first = store.keep(id, name: "Werk")
        check("a group gets one real folder with its name", first?.lastPathComponent == "Werk" && names(id) == ["Werk"] && store.keep(id, name: "Werk") == first)
        let square = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }
        let isSet = first.map { NSWorkspace.shared.setIcon(square, forFile: $0.path, options: []) } ?? false
        check("an icon on the folder is seen", isSet && first.map(GroupFolders.hasIcon) == true)
        let renamed = store.keep(id, name: "Werk/thuis"), capital = store.keep(id, name: "werk thuis")
        check("another name renames the same folder and keeps its icon", renamed?.lastPathComponent == "Werk thuis"
              && capital?.lastPathComponent == "werk thuis" && names(id) == ["werk thuis"] && capital.map(GroupFolders.hasIcon) == true)
        // Someone made a folder with the new name: neither is touched, and the one with the icon stays the group's.
        let other = root.appendingPathComponent(id.uuidString).appendingPathComponent("Spelen")
        try? files.createDirectory(at: other, withIntermediateDirectories: false)
        check("a rename never goes over another folder", store.keep(id, name: "Spelen")?.lastPathComponent == "werk thuis" && names(id) == ["Spelen", "werk thuis"])
        try? files.removeItem(at: other)

        // Links lead nowhere, at every level.
        let away = folder.appendingPathComponent("Away", isDirectory: true), linked = UUID(), child = UUID()
        try? files.createDirectory(at: away, withIntermediateDirectories: true)
        try? files.createSymbolicLink(at: root.appendingPathComponent(linked.uuidString), withDestinationURL: away)
        try? files.createDirectory(at: root.appendingPathComponent(child.uuidString), withIntermediateDirectories: true)
        try? files.createSymbolicLink(at: root.appendingPathComponent(child.uuidString).appendingPathComponent("Werk"), withDestinationURL: away)
        let rootLink = folder.appendingPathComponent("Groups link")
        try? files.createSymbolicLink(at: rootLink, withDestinationURL: away)
        _ = store.keep(child, name: "Werk")
        check("a link is never the folder of a group", store.keep(linked, name: "x") == nil && store.folder(of: child) == nil
              && GroupFolders(root: rootLink).keep(UUID(), name: "x") == nil && ((try? files.contentsOfDirectory(atPath: away.path)) ?? ["?"]).isEmpty)

        // Cleaning up.
        let gone = UUID(), inProfile = UUID(), inCopy = UUID(), full = UUID()
        for one in [gone, inProfile, inCopy, full] { _ = store.keep(one, name: "Groep") }
        if let there = store.folder(of: gone) { _ = NSWorkspace.shared.setIcon(square, forFile: there.path, options: []) }
        let letter = store.folder(of: full)!.appendingPathComponent("brief.txt")
        try? Data("van mij".utf8).write(to: letter)
        try? files.createDirectory(at: root.appendingPathComponent("Not ours"), withIntermediateDirectories: true)
        let copy = folder.appendingPathComponent("group copy.json"), broken = folder.appendingPathComponent("group broken.json")
        try? Data(#"{"future": [{"deep": {"id": "\#(inCopy.uuidString.lowercased())"}}]}"#.utf8).write(to: copy)
        try? Data("{ not json".utf8).write(to: broken)
        check("one settings file that cannot be read: no folder goes", store.clean(keeping: [id], files: [copy, broken]) == 0 && store.folder(of: gone) != nil)
        check("one settings file that is gone: no folder goes", store.clean(keeping: [id], files: [copy, folder.appendingPathComponent("nowhere.json")]) == 0)
        store.clean(keeping: [id, inProfile], files: [copy])
        check("the folder of a group that is nowhere any more goes, with its icon", names(gone).isEmpty && !files.fileExists(atPath: root.appendingPathComponent(gone.uuidString).path))
        check("groups in My Dock, a profile or a copy of the settings keep their folder", [id, inProfile, inCopy].allSatisfy { store.folder(of: $0) != nil })
        check("a folder with something of yours in it always stays", files.fileExists(atPath: letter.path)
              && files.fileExists(atPath: root.appendingPathComponent("Not ours").path) && files.fileExists(atPath: away.path))

        // From the side: another spelling of é, an icon that is a link or a folder, and a locked folder.
        let accent = UUID(), trick = UUID(), locked = UUID()
        try? files.createDirectory(atPath: root.appendingPathComponent(accent.uuidString).path + "/Cafe\u{301}", withIntermediateDirectories: true)
        check("é written in two ways is one folder", store.keep(accent, name: "Caf\u{e9}") != nil && names(accent).count == 1)
        let tricky = store.keep(trick, name: "Groep")!, secret = away.appendingPathComponent("secret.txt")
        try? Data("geheim".utf8).write(to: secret)
        try? files.createSymbolicLink(at: tricky.appendingPathComponent(GroupFolders.iconFile), withDestinationURL: secret)
        check("a link that says it is the icon is not one", !GroupFolders.hasIcon(tricky))
        store.clean(keeping: [id, inProfile, inCopy, accent], files: [copy])
        check("cleaning up never follows that link", (try? Data(contentsOf: secret)) == Data("geheim".utf8) && names(trick).isEmpty)
        let iconFolder = store.keep(trick, name: "Groep")!.appendingPathComponent(GroupFolders.iconFile)
        try? files.createDirectory(at: iconFolder, withIntermediateDirectories: true)
        try? Data("x".utf8).write(to: iconFolder.appendingPathComponent("x"))
        store.clean(keeping: [], files: [copy])
        check("a folder that is called like the icon stays, with what is in it", files.fileExists(atPath: iconFolder.appendingPathComponent("x").path))
        let shut = store.keep(locked, name: "Dicht")!
        try? files.setAttributes([.posixPermissions: 0o555], ofItemAtPath: shut.deletingLastPathComponent().path)
        check("a locked folder keeps its old name, and still counts", store.keep(locked, name: "Open")?.lastPathComponent == "Dicht")
        try? files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: shut.deletingLastPathComponent().path)

        // Ids: your own profile keeps them, a file from someone else never.
        let group = DockEntry.folder("Werk", ["/Applications/A.app"])
        var my = MyDockSettings()
        my.entries = [group, group]
        let file = DockFile(my)
        var profile = MyDockSettings(), shared = MyDockSettings()
        file.apply(to: &profile, keepsIDs: true)
        file.apply(to: &shared)
        check("a profile keeps the ids of its groups, and never one twice", profile.entries.count == 2 && profile.entries[0].id == group.id && profile.entries[1].id != group.id)
        check("a Dock file from outside always gets new ids", shared.entries.count == 2 && !shared.entries.contains { $0.id == group.id })

        let wish = IkoonikoLink.Wish.group(id, folder: "/private/secret")
        check("Ikooniko hears only the id of a group, never a path", wish.message.object == id.uuidString && wish.feature == "open-group"
              && wish.message.name.rawValue == "io.github.catelixs.ikooniko.open-group")
    }

    /// What someone new sees: one line at a time, each once, and words that find something.
    private static func newcomer() {
        var prefs = Preferences()
        func next(login: Bool = false, download: Bool = false) -> FirstHints.Kind? { FirstHints.next(prefs, opensAtLogin: login, fromDownload: download) }
        check("no hints before the welcome is over or without My Dock", next() == nil)
        prefs.knowsBasics = true
        check("no hints while My Dock is off", next() == nil)
        prefs.myDock.isOn = true
        check("first: two Docks", next() == .twoDocks)
        prefs.myDock.hidesRealDock = true
        check("not when My Dock already took the place, then the login", next() == .login && next(login: true) == nil && next(download: true) == nil)
        (prefs.myDock.hidesRealDock, prefs.knowsTwoDocks, prefs.knowsLogin) = (false, true, true)
        check("both once", next() == nil)
        var back = Preferences()
        back.myDock.isOn = true
        Backups.restore(back, into: &prefs)
        check("putting a backup back does not bring the hints back", prefs.knowsTwoDocks && prefs.knowsLogin)
        let saved = (try? JSONEncoder().encode(prefs)).flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) }
        check("the hints stay away after a restart", saved?.knowsTwoDocks == true && saved?.knowsLogin == true)

        func first(_ word: String) -> String? { SettingsPlace.find(word).first?.id }
        check("words of someone new find something", ["reset", "delete", "remove", "two docks", "uninstall", "twee docks", "verwijderen", "standaard", "default", "trash"].allSatisfy { first($0) != nil })
        check("a folder is first of all one in My Dock", first("folder") == "edit" && first("map") == "edit" && first("reset") != nil)
        check("a browser that calls itself work is Internet", AppKind.of(id: "x.browser", category: "public.app-category.productivity", opensWeb: true) == .internet
              && AppKind.of(id: "x.editor", category: "public.app-category.productivity") == .work
              && AppKind.of(id: "x.terminal", category: "public.app-category.developer-tools", opensWeb: true) == .tools)
    }

    private static func placesAndRules(_ folder: URL) {
        // Auto-hide: the mouse resting at the very edge, below the bar, keeps My Dock up (it popped up over and over).
        let screenRect = NSRect(x: 0, y: 0, width: 1000, height: 800), bar = NSRect(x: 300, y: 6, width: 400, height: 120)
        check("mouse at the bottom edge below the bar counts", MyDock.isAtEdge(NSPoint(x: 500, y: 0), edge: .bottom, screen: screenRect, bar: bar))
        check("mouse in the strip between edge and bar counts", MyDock.isAtEdge(NSPoint(x: 500, y: 5), edge: .bottom, screen: screenRect, bar: bar))
        check("mouse at the edge beside the bar does not count", !MyDock.isAtEdge(NSPoint(x: 100, y: 0), edge: .bottom, screen: screenRect, bar: bar))
        check("My Dock in sight keeps looking where the mouse is", !MyDock.mayRest(tucked: false, stillFor: 60))
        check("My Dock that is away rests when the mouse lies still", MyDock.mayRest(tucked: true, stillFor: 1.5) && !MyDock.mayRest(tucked: true, stillFor: 0.5))
        check("mouse higher up does not count as the edge", !MyDock.isAtEdge(NSPoint(x: 500, y: 300), edge: .bottom, screen: screenRect, bar: bar))
        let settings = AppSettings.shared, my = MyDock.shared, kept = settings.values
        defer { settings.change { $0 = kept } }
        // Favourite folders.
        let place = folder.appendingPathComponent("Fav", isDirectory: true)
        try? FileManager.default.createDirectory(at: place.appendingPathComponent("Inside"), withIntermediateDirectories: true)
        for n in 0..<70 { FileManager.default.createFile(atPath: place.appendingPathComponent("file \(n).txt").path, contents: Data()) }
        FileManager.default.createFile(atPath: place.appendingPathComponent(".hidden").path, contents: Data())
        let found = Places.items(in: place.path)
        check("a favourite folder shows at most \(Places.maxItems) items, without hidden files", found?.items.count == Places.maxItems && found?.more == true
              && found?.items.contains { $0.lastPathComponent == ".hidden" } == false)
        check("a folder Dockiko may not read gives nothing, never a crash", Places.items(in: "/nothing/here") == nil)
        check("only a clean place is a favourite folder", Places.clean("/a/../etc") == nil && Places.clean("relative") == nil && Places.clean("/Users/x/") == "/Users/x")
        check("an app is no favourite folder", !Places.isFolder("/System/Applications/Notes.app") && Places.isFolder(place.path))
        settings.change { $0.myDock.entries = [] ; $0.dockLocked = false }
        my.add([place, place, URL(fileURLWithPath: "/System/Applications/Notes.app")])
        check("a folder dropped on My Dock becomes a favourite folder, once", settings.values.myDock.entries.filter { $0.place == place.path }.count == 1
              && settings.values.myDock.entries.count == 2)
        my.rebuild()
        check("a favourite folder gets a tile, and a click is no app", my.tiles.contains { $0.entry?.place == place.path && $0.path == nil })
        let odd = #"{"name": "x", "place": "/tmp/../etc", "path": "/Applications/A.app"}"#
        check("a place with a way around is refused", (try? JSONDecoder().decode(DockEntry.self, from: Data(odd.utf8)))?.place == nil)
        let both = #"{"name": "x", "place": "/Users", "path": "/Applications/A.app", "apps": ["/B.app"]}"#
        let entry = try? JSONDecoder().decode(DockEntry.self, from: Data(both.utf8))
        check("a favourite folder is never an app or a group at the same time", entry?.place == "/Users" && entry?.path == nil && entry?.apps.isEmpty == true && entry?.isFolder == false)
        var back = MyDockSettings()
        (try? DockFile.read(DockFile(settings.values.myDock).data()))?.apply(to: &back)
        check("a profile keeps its favourite folders", back.entries.contains { $0.place == place.path })
        // Recent files.
        check("only clean kinds go to Spotlight", RecentFiles.isSafeType("public.plain-text") && !RecentFiles.isSafeType("x\" || true") && !RecentFiles.isSafeType(""))
        check("too general kinds are left out", !RecentFiles.types(of: "/System/Applications/TextEdit.app").contains("public.data")
              && RecentFiles.types(of: "/System/Applications/TextEdit.app").contains("public.plain-text"))
        check("an app without documents asks nothing", RecentFiles.query(types: []) == nil)
        let start = Date()
        _ = RecentFiles.search(types: RecentFiles.types(of: "/System/Applications/TextEdit.app"))
        check("looking for recent files is quick", Date().timeIntervalSince(start) < 3)
        // Profiles that switch by themselves.
        var prefs = Preferences()
        var work = DockProfile(name: "Work", dock: DockFile(MyDockSettings())), games = DockProfile(name: "Games", dock: DockFile(MyDockSettings()))
        let home = DockProfile(name: "Home", dock: DockFile(MyDockSettings()))
        (work.rule.from, work.rule.to, work.rule.weekdaysOnly) = (9 * 60, 17 * 60, true)
        games.rule.apps = ["com.example.game"]
        prefs.profiles = [work, games, home]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        func at(_ day: Int, _ hour: Int) -> Date { calendar.date(from: DateComponents(year: 2027, month: 1, day: day, hour: hour))! }
        // 4 January 2027 is a Monday, 9 January a Saturday.
        check("a time rule fits on a weekday within its time", AutoProfiles.wanted(prefs, front: "com.apple.Safari", now: at(4, 10), calendar: calendar) == work.id)
        check("not outside its time or on the weekend", AutoProfiles.wanted(prefs, front: nil, now: at(4, 18), calendar: calendar) == nil
              && AutoProfiles.wanted(prefs, front: nil, now: at(9, 10), calendar: calendar) == nil)
        check("an app wins over a time", AutoProfiles.wanted(prefs, front: "com.example.game", now: at(4, 10), calendar: calendar) == games.id)
        prefs.otherwiseProfile = home.id
        check("otherwise the chosen profile", AutoProfiles.wanted(prefs, front: nil, now: at(4, 20), calendar: calendar) == home.id)
        var night = ProfileRule()
        (night.from, night.to) = (22 * 60, 6 * 60)
        check("a time over midnight works", night.fits(at(4, 23), calendar: calendar) && night.fits(at(5, 2), calendar: calendar) && !night.fits(at(5, 12), calendar: calendar))
        let oddRule = #"{"apps": ["", "a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l"], "from": 99999, "to": 60}"#
        let rule = try? JSONDecoder().decode(ProfileRule.self, from: Data(oddRule.utf8))
        check("odd rules are made safe", rule?.apps.count == ProfileRule.maxApps && rule?.from == nil && rule?.to == nil)
        settings.change { $0.profiles = [work, home]; $0.otherwiseProfile = home.id }
        settings.change { Profiles.remove(home.id, in: &$0) }
        check("removing the otherwise profile forgets it", settings.values.otherwiseProfile == nil)
    }
}
#endif
