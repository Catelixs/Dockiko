import SwiftUI

// Moving icons on My Dock itself: drag one to another place, as on the Dock of macOS. The others make room while you
// drag; let go far away and it goes back. Let go of an app over the middle of a group and it goes into that group. An open app behind the thin line stays in My Dock when you put it between
// your own apps. Everything is measured on the Dock at rest (see DockRuler).

/// The tile that is with the mouse now.
struct Carried: Equatable {
    var id: String
    var screen: String
    /// The tiles as they would be when you let go here.
    var order: [DockTile]
    /// The group it goes into when you let go here.
    var group: String?
    /// Let go: the icon is on its way to its place.
    var lands = false
}

/// Where the icon with the mouse is. Apart from My Dock, so only that icon is drawn again at every move, not the whole Dock.
final class DockCarry: ObservableObject {
    /// The middle of the icon in the window of My Dock, counted from the top left.
    @Published var at = CGPoint.zero
    /// Where the button went down: a drag that was broken off never picks up another icon.
    fileprivate var start: CGPoint?
    /// The middle of the tile along the bar, and of its icon in the window, when the drag began.
    fileprivate var middle = 0.0, icon = CGPoint.zero
    fileprivate var turn = 0
}

extension DockRuler {
    /// The tile at a place along the bar, also a space, a line or a label.
    func grab(along: Double, across: Double, in tiles: [DockTile]) -> Int? {
        if let id = tile(along: along, across: across, in: tiles, holds: true) { return tiles.firstIndex { $0.id == id } }
        guard across >= -6, across <= thickness else { return nil }
        // A line is only 2 points wide.
        return spots(tiles).tiles.firstIndex { along >= $0.lowerBound - gap / 2 && along <= $0.upperBound + gap / 2 }
    }

    /// The tiles with one of them dragged so far that its middle is at `middle`. Your own apps stay before the thin
    /// line; an open app behind it only moves when it is dragged over that line, and then it is one of your own.
    func moved(_ tiles: [DockTile], _ id: String, to middle: Double) -> [DockTile] {
        guard let tile = tiles.first(where: { $0.id == id }) else { return tiles }
        let own = tiles.filter { $0.entry != nil && $0.id != id }
        guard !own.isEmpty else { return tiles }
        let long = length(of: tile), spots = spots(own).tiles, end = spots[spots.count - 1].upperBound + gap
        if tile.entry == nil, middle >= end + long / 4 { return tiles }
        let starts = spots.map(\.lowerBound) + [end]
        guard let place = starts.indices.min(by: { abs(starts[$0] + long / 2 - middle) < abs(starts[$1] + long / 2 - middle) }) else { return tiles }
        return Self.order(tiles, tile, at: place)
    }

    /// The tiles with one of them at a place among your own.
    private static func order(_ tiles: [DockTile], _ tile: DockTile, at place: Int) -> [DockTile] {
        var own = tiles.filter { $0.entry != nil && $0.id != tile.id }, open = tiles.filter { $0.entry == nil && $0.id != tile.id }, tile = tile
        tile.lineBefore = false
        own.insert(tile, at: place)
        for index in open.indices { open[index].lineBefore = index == 0 }
        return own + open
    }

    /// As `moved`, but an app over the middle of a group goes into that group. The group stays where it is until the
    /// app is past its middle: otherwise it would step aside before you are there.
    func carried(_ tiles: [DockTile], _ id: String, to middle: Double) -> (order: [DockTile], group: String?) {
        guard let from = tiles.firstIndex(where: { $0.id == id }), tiles[from].path != nil else { return (moved(tiles, id, to: middle), nil) }
        for (index, spot) in spots(tiles).tiles.enumerated() where index != from && tiles[index].entry?.isFolder == true {
            guard middle >= spot.lowerBound - gap / 2, middle <= spot.upperBound + gap / 2,
                  let own = tiles.filter({ $0.entry != nil && $0.id != id }).firstIndex(where: { $0.id == tiles[index].id }) else { continue }
            let rim = (spot.upperBound - spot.lowerBound) * 0.2, left = from < index
            if left ? middle >= spot.upperBound - rim : middle <= spot.lowerBound + rim { break }
            let inside = middle > spot.lowerBound + rim && middle < spot.upperBound - rim
            return (Self.order(tiles, tiles[from], at: left ? own : own + 1), inside ? tiles[index].id : nil)
        }
        return (moved(tiles, id, to: middle), nil)
    }

    /// The middle of the icon of a tile, along the bar: with a name below it at the left or right that is not the middle of the tile.
    func iconMiddle(_ tile: DockTile, _ spot: ClosedRange<Double>) -> Double {
        names && vertical && tile.entry?.space == nil ? spot.lowerBound + size / 2 : (spot.lowerBound + spot.upperBound) / 2
    }

    /// The middle of an icon at rest, from the side of the bar at the edge of the screen.
    var iconAcross: Double {
        let outside = names ? size * 0.16 : dots.room(size: size)
        if vertical { return outside + (names ? max(size, size * (1 + spacing) - 2) : size) / 2 }
        return outside + (names ? MyDock.nameHeight(size: size, dots: dots) : 0) + size / 2
    }
}

extension MyDock {
    /// Your apps with the dragged one at its new place. What is not in sight (an app that is away for now) stays where it was.
    static func entries(_ entries: [DockEntry], with order: [DockTile], moved id: String, as entry: DockEntry) -> [DockEntry] {
        guard let at = order.firstIndex(where: { $0.id == id }) else { return entries }
        var all = entries.filter { $0.id != entry.id }
        if at > 0, let before = all.firstIndex(where: { $0.id == order[at - 1].entry?.id }) {
            all.insert(entry, at: before + 1)
        } else if at + 1 < order.count, let after = all.firstIndex(where: { $0.id == order[at + 1].entry?.id }) {
            all.insert(entry, at: after)
        } else {
            return entries
        }
        return all
    }

    /// The mouse went from `start` to `now` with the button down; both from the top left of the window of My Dock.
    func drag(from start: CGPoint, to now: CGPoint, screen: String) {
        guard let room = room(of: screen) else { return }
        let ruler = DockRuler(options, size: size)
        if carry.start != start {
            carry.start = start
            carried = nil
            let (along, across) = spot(at: NSPoint(x: start.x, y: room.height - start.y), in: room)
            guard !isLocked, !tucked, let index = ruler.grab(along: along, across: across, in: tiles) else { return }
            let own = ruler.spots(tiles).tiles[index]
            carry.turn += 1
            carry.middle = (own.lowerBound + own.upperBound) / 2
            carry.icon = iconPoint(index, in: room)
            carry.at = carry.icon
            // Nothing grows and no name shows while you drag.
            hovered = nil
            carried = Carried(id: tiles[index].id, screen: screen, order: tiles)
        }
        guard var new = carried, !new.lands else { return }
        // The icon stays whole: its window ends a little above the bar.
        let edge = size * 0.6 + 4
        carry.at = CGPoint(x: min(max(carry.icon.x + now.x - start.x, edge), max(edge, room.width - edge)),
                           y: min(max(carry.icon.y + now.y - start.y, edge), max(edge, room.height - edge)))
        let (_, across) = spot(at: NSPoint(x: now.x, y: room.height - now.y), in: room)
        let moved = options.edge == .bottom ? now.x - start.x : now.y - start.y
        (new.order, new.group) = across > ruler.thickness + size * 1.5 ? (tiles, nil) : ruler.carried(tiles, new.id, to: carry.middle + moved)
        if new != carried { carried = new }
    }

    /// The button is up: the icon stays where it is now.
    func endDrag() {
        carry.start = nil
        guard var done = carried, !done.lands else { return }
        if !isLocked, let group = done.group, let tile = tiles.first(where: { $0.id == done.id }), putInto(group, tile) {
            // The icon of the group shows it now.
            carried = nil
            play(.pop, on: group)
            return
        }
        if !isLocked, done.order.map(\.id) != tiles.map(\.id), let tile = tiles.first(where: { $0.id == done.id }) {
            let entry = tile.entry ?? tile.path.map(DockEntry.app)
            if let entry, tile.entry != nil || options.entries.count < MyDockSettings.maxEntries {
                settings.change { $0.myDock.entries = Self.entries($0.myDock.entries, with: done.order, moved: done.id, as: entry) }
                done.id = entry.id.uuidString
                // At once: the old order must not show for a moment.
                rebuild()
            }
        }
        land(done)
    }

    /// Broken off: everything as it was.
    func cancelDrag() {
        guard let carried, !carried.lands else { return }
        land(carried)
    }

    private func land(_ done: Carried) {
        var done = done
        done.order = tiles
        done.group = nil
        done.lands = true
        carried = done
        let calm = isCalm || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, turn = carry.turn
        if let room = room(of: done.screen), let index = tiles.firstIndex(where: { $0.id == done.id }) {
            let place = iconPoint(index, in: room)
            withAnimation(calm ? nil : .easeOut(duration: 0.16)) { carry.at = place }
        }
        // Until then a click does not count: it belongs to this drag.
        DispatchQueue.main.asyncAfter(deadline: .now() + (calm ? 0.02 : 0.18)) { [weak self] in
            guard let self, self.carry.turn == turn, self.carried?.lands == true else { return }
            self.carried = nil
        }
    }

    /// The tiles changed under the drag (an app opened or quit): the order is worked out again, or the drag ends when its icon is gone.
    func followTiles() {
        guard var now = carried else { return }
        guard tiles.contains(where: { $0.id == now.id }) else { carried = nil; return }
        now.order = tiles
        now.group = nil
        if now != carried { carried = now }
    }

    private func iconPoint(_ index: Int, in room: NSSize) -> CGPoint {
        let ruler = DockRuler(options, size: size), (spots, length) = ruler.spots(tiles)
        let along = ruler.iconMiddle(tiles[index], spots[index]) - length / 2, across = ruler.iconAcross + 4
        switch options.edge {
        case .bottom: return CGPoint(x: room.width / 2 + along, y: room.height - across)
        case .left: return CGPoint(x: across, y: room.height / 2 + along)
        case .right: return CGPoint(x: room.width - across, y: room.height / 2 + along)
        }
    }
}

/// The icon that is with the mouse. A space, a line or a label just moves along in the bar.
struct CarriedIcon: View {
    let dock: MyDock
    let tile: DockTile
    let lands: Bool
    /// Over a group: small, as it will be in there.
    let goesIn: Bool
    let dark: Bool
    let calm: Bool
    @ObservedObject var carry: DockCarry

    var body: some View {
        TileView(dock: dock, tile: tile, size: dock.size, scale: 1, edge: .bottom, dark: dark).icon(dock.size)
            .frame(width: dock.size, height: dock.size)
            .scaleEffect(lands ? 1 : goesIn ? 0.6 : 1.1)
            .shadow(color: .black.opacity(lands ? 0 : 0.35), radius: 6, y: 3)
            .animation(calm ? nil : .easeOut(duration: 0.16), value: lands)
            .animation(calm ? nil : .easeOut(duration: 0.16), value: goesIn)
            .position(carry.at)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
