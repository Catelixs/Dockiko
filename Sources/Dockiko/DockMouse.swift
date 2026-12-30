import AppKit

// Where everything in My Dock is, and which icon the mouse is over. It is worked out from the Dock at rest, never from
// the icons that grow: with those, the room between two icons counted as "gone", so the whole Dock shrank and grew
// again on the way from one icon to the next.

struct DockRuler {
    var size: Double
    var spacing = 0.18
    var names = false
    var dots = DotStyle.none
    var vertical = false

    init(size: Double, spacing: Double = 0.18, names: Bool = false, dots: DotStyle = .none, vertical: Bool = false) {
        (self.size, self.spacing, self.names, self.dots, self.vertical) = (size, spacing, names, dots, vertical)
    }

    init(_ my: MyDockSettings, size: Double) {
        self.init(size: size, spacing: my.spacing, names: my.showsNames, dots: my.dots, vertical: my.edge != .bottom)
    }

    var gap: Double { size * spacing }

    /// How long one tile is along the edge; `scale`: how much bigger its icon is now. A name makes it longer.
    func length(of tile: DockTile, scale: Double = 1) -> Double {
        switch tile.entry?.space {
        case .space: return size * 0.5
        case .line: return 2
        case .label: return MyDock.labelWidth(tile.entry?.name ?? "", size: size)
        case nil:
            guard names else { return size * scale }
            if vertical { return size * scale + dots.nameGap(size: size) + (min(12, max(9, size * 0.2)) * 1.25).rounded(.up) }
            return max(size * scale, size * (1 + spacing) - 2)
        }
    }

    /// Where each tile starts and ends, counted from the start of the bar, and how long the bar is.
    func spots(_ tiles: [DockTile], scale: (Int) -> Double = { _ in 1 }) -> (tiles: [ClosedRange<Double>], length: Double) {
        var at = size * 0.25, spots: [ClosedRange<Double>] = []
        for (index, tile) in tiles.enumerated() {
            if tile.lineBefore { at += 1.5 + gap }
            let long = length(of: tile, scale: scale(index))
            spots.append(at...(at + long))
            at += long + gap
        }
        return (spots, max(0, at - (tiles.isEmpty ? 0 : gap)) + size * 0.25)
    }

    /// How thick the bar is, from the side at the edge of the screen.
    var thickness: Double {
        let pad = size * 0.16, outside = names ? pad : dots.room(size: size)
        if vertical { return (names ? max(size, size * (1 + spacing) - 2) : size) + pad + outside }
        return size + pad + outside + (names ? MyDock.nameHeight(size: size, dots: dots) : 0)
    }

    /// The tile at a place: `along` from the start of the bar at rest, `across` from its side at the edge of the screen.
    /// The room between two icons belongs to the nearest one. Nil over a space, a line or a label, and beside the bar.
    /// `holds`: an icon is chosen already; then the part of it that sticks out above the bar counts too.
    func tile(along: Double, across: Double, in tiles: [DockTile], holds: Bool) -> String? {
        guard across >= -6, across <= thickness + (holds ? size * 0.55 : 0) else { return nil }
        let (spots, length) = spots(tiles)
        guard along >= 0, along <= length else { return nil }
        guard let index = spots.indices.min(by: { away(along, spots[$0]) < away(along, spots[$1]) }), tiles[index].entry?.space == nil else { return nil }
        return tiles[index].id
    }

    private func away(_ at: Double, _ spot: ClosedRange<Double>) -> Double { max(spot.lowerBound - at, at - spot.upperBound, 0) }
}

/// The room My Dock is drawn in. It tells where the mouse is, also while another app is in front.
final class DockRoom: NSView {
    private let screen: String

    init(_ content: NSView, screen: String) {
        self.screen = screen
        super.init(frame: .zero)
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        addSubview(content)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { moved(event) }
    override func mouseMoved(with event: NSEvent) { moved(event) }
    override func mouseExited(with event: NSEvent) {
        #if DEBUG
        if MyDock.shared.testMouse != nil { return }
        #endif
        MyDock.shared.mouseLeft(screen)
    }

    private func moved(_ event: NSEvent) {
        #if DEBUG
        // The mouse test: the real mouse may lie on this Dock too, and does not count then.
        if let test = MyDock.shared.testMouse, let window, window.convertPoint(toScreen: event.locationInWindow) != test { return }
        #endif
        MyDock.shared.mouse(at: event.locationInWindow, in: bounds.size, screen: screen)
    }
}
