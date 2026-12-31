import AppKit
import SwiftUI

// The top of the page My Dock: your Dock, always in sight. It shows the choice under the mouse, and a click on a part
// of it brings you to the settings of that part.

/// Always in sight while you change something: your Dock, and what belongs to it at both sides.
struct Stage<Picture: View, Leading: View, Side: View>: View {
    var height = 112.0
    @ViewBuilder var picture: Picture
    @ViewBuilder var leading: Leading
    @ViewBuilder var side: Side
    @Environment(\.uiStyle) private var style

    var body: some View {
        picture.frame(maxWidth: .infinity).frame(height: height)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .overlay(alignment: .topLeading) { leading.padding(.leading, 12).padding(.top, 12) }
            .overlay(alignment: .topTrailing) { side.padding(.trailing, 14).padding(.top, 12) }
            .background(style.area(tinted: true, corner: 18))
            .padding(.horizontal, 24)
            .frame(maxWidth: 980)
    }
}

struct MyDockStage: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var state: ViewState
    @Local private var part: StagePart? = pinned
    #if DEBUG
    /// `--stage N`: the mouse "over" one icon of the Dock at the top, or over the bar with -1, for pictures.
    private static var pinned: StagePart? {
        guard let i = CommandLine.arguments.firstIndex(of: "--stage"), i + 1 < CommandLine.arguments.count, let n = Int(CommandLine.arguments[i + 1]) else { return nil }
        let all = AppSettings.shared.values.myDock.entries
        return all.indices.contains(n) ? .icon(all[n].id) : .bar
    }
    #else
    private static var pinned: StagePart? { nil }
    #endif

    var body: some View {
        Stage(height: 144) {
            VStack(spacing: 2) {
                StageDock(settings: settings, state: state, part: $part).padding(.top, 36)
                StageLine(part: part, isOff: !settings.values.myDock.isOn)
            }
        } leading: {
            HStack(spacing: 6) {
                Button { state.undo() } label: { Label(L("Undo"), systemImage: "arrow.uturn.backward") }
                    .disabled(!settings.canUndo).explained(L("Undo the last change (⌘Z)"))
                if settings.canRedo {
                    Button { state.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                        .explained(L("Redo (⇧⌘Z)")).accessibilityLabel(L("Redo"))
                }
            }
        } side: {
            HStack(spacing: 14) {
                ProfilesButton(settings: settings, state: state)
                Toggle(L("Show My Dock"), isOn: settings.showsMyDock).toggleStyle(.switch)
                    .explained(L("Puts My Dock on your screen, or takes it away. Your apps and look stay."))
            }
        }
    }
}

/// The profiles, next to the switch of My Dock: which one is in use, and all of them in a pop-up.
struct ProfilesButton: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var state: ViewState

    var body: some View {
        let active = settings.values.profiles.first { $0.id == settings.values.activeProfile }
        Button { state.showsProfiles.toggle() } label: {
            HStack(spacing: 4) {
                Text(active.map { L("Profile: %@", $0.name) } ?? L("Profiles")).lineLimit(1).frame(maxWidth: 150).fixedSize()
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
            }
        }
        .explained(L("Keep more than one Dock, for example Work and Free time, and switch between them."))
        .popover(isPresented: $state.showsProfiles, arrowEdge: .bottom) {
            ScrollView { ProfilesCard(settings: settings).padding(12) }
                .frame(width: 520).frame(maxHeight: 460).fixedSize(horizontal: false, vertical: true)
        }
    }
}

enum StagePart: Equatable {
    case bar, icon(UUID)

    var text: String {
        switch self {
        case .bar: return L("The bar: theme, glass, colours and corners")
        case .icon: return L("The icons: size, room, names and marks")
        }
    }
}

/// One line under the Dock: what you see, or what a click does.
private struct StageLine: View {
    let part: StagePart?
    let isOff: Bool
    @ObservedObject private var trying = Trying.shared

    var body: some View {
        let text = trying.offer?.text ?? part?.text
        Text(text ?? (isOff ? L("My Dock is off: you only change this example") : L("Click a part to change it, or drag an icon to another place")))
            .font(.caption.weight(text == nil ? .regular : .medium)).lineLimit(1).minimumScaleFactor(0.8)
            .foregroundColor(text == nil ? .quiet : .primary)
            .frame(height: 16)
    }
}

/// Your Dock with the choice under the mouse; it plays what the choice does.
private struct StageDock: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var state: ViewState
    @Binding var part: StagePart?
    @ObservedObject private var trying = Trying.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The icon the pretended mouse is over, and the movement of an app that opens.
    @Local private var at: UUID?
    @Local private var opening: UUID?
    @Local private var motion = TileMotion()
    /// The icon you drag, and where the mouse is. Goes away by itself, also when the drag is broken off.
    @GestureState private var drag: Drag?

    private struct Drag: Equatable { var id: UUID; var x: Double; var y: Double }

    var body: some View {
        var my = trying.shown(settings.values.myDock)
        let show = trying.offer?.show, still = reduceMotion || settings.values.calm
        // A movement needs something that moves: without an effect under the mouse, icons get bigger for a moment.
        if show == .mouse && trying.offer?.id.hasPrefix("curve") == true && my.underMouse == .none { my.underMouse = .magnify }
        var over = at
        if over == nil, drag == nil, case .icon(let id) = part { over = id }
        return GeometryReader { geo in
            let side = DockRow.fit(my, in: geo.size, most: 0.72)
            Group {
                if side < 12 {
                    ScrollView(.horizontal, showsIndicators: false) { row(my, 12, over, still) }
                } else { row(my, side, over, still) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task(id: trying.offer?.id) {
            (at, opening, motion) = (nil, nil, TileMotion())
            guard let offer = trying.offer, offer.show != .look else { return }
            let icons = settings.values.myDock.entries.filter { $0.space == nil }.map(\.id)
            guard !icons.isEmpty else { return }
            // In the middle, where you look.
            let shown = Array(icons.dropFirst(max(0, icons.count / 2 - 2)).prefix(5))
            if offer.show == .open {
                guard !still, let effect = OpenEffect(rawValue: offer.id.replacingOccurrences(of: "open ", with: "")) else { return }
                opening = shown[shown.count / 2]
                await effect.play { motion = $0 }
            } else if still {
                at = shown[shown.count / 2]
            } else {
                let movement = trying.shown(settings.values.myDock).movement
                let wait = max(0.3, min(movement.hasTime ? movement.duration : 0, 1.2))
                while !Task.isCancelled {
                    for id in shown {
                        at = id
                        guard await OpenEffect.wait(wait) else { return }
                    }
                }
            }
        }
        // Everything it does can also be reached with the parts and the search field below it.
        .accessibilityHidden(true)
    }

    private func row(_ my: MyDockSettings, _ side: Double, _ over: UUID?, _ still: Bool) -> some View {
        // The mouse is measured on a frame as long as the Dock at rest, never on the icons that grow.
        let touched = { (x: Double) in DockRow.part(at: x, entries: my.entries, side: side, spacing: my.spacing) }
        let shown = drag.map { Self.moved(my.entries, $0, side: side, spacing: my.spacing) } ?? my.entries
        let row = DockRow(my: my, entries: shown, side: side, over: over, opening: opening, motion: motion, still: still, isLit: part == .bar && drag == nil, lifted: drag?.id)
        return row
            .animation(still ? nil : .spring(response: 0.25, dampingFraction: 0.85), value: shown.map(\.id))
            .frame(width: my.entries.isEmpty ? nil : DockRow.spots(my.entries, side: side, spacing: my.spacing).length)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                var now: StagePart?
                if case .active(let point) = phase { now = touched(point.x) }
                if part != now { part = now }
            }
            .overlay(alignment: .topLeading) {
                if let drag, let entry = my.entries.first(where: { $0.id == drag.id }), entry.space == nil {
                    row.icon(entry, DockBackground.isDark(my.theme)).frame(width: side * 1.15, height: side * 1.15)
                        .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
                        .position(x: drag.x, y: drag.y).allowsHitTesting(false)
                }
            }
            .onTapGesture { state.section = touched($0.x) == .bar ? .bar : .icons }
            .gesture(DragGesture(minimumDistance: 6).updating($drag) { now, drag, _ in
                guard let id = drag?.id ?? DockRow.entry(at: now.startLocation.x, entries: my.entries, side: side, spacing: my.spacing) else { return }
                drag = Drag(id: id, x: now.location.x, y: now.location.y)
            }.onEnded { end in
                guard let id = DockRow.entry(at: end.startLocation.x, entries: my.entries, side: side, spacing: my.spacing) else { return }
                let drag = Drag(id: id, x: end.location.x, y: end.location.y)
                settings.change { $0.myDock.entries = Self.moved($0.myDock.entries, drag, side: side, spacing: my.spacing) }
            })
    }

    /// The order with the dragged icon where the mouse is. Far above or below the Dock it goes back to its own place.
    private static func moved(_ entries: [DockEntry], _ drag: Drag, side: Double, spacing: Double) -> [DockEntry] {
        guard drag.y > -side * 1.5, drag.y < side * 3 else { return entries }
        return DockRow.moved(entries, drag.id, to: drag.x, side: side, spacing: spacing)
    }
}

/// A Dock in a picture: its look, and the apps and folders in their order.
struct DockRow: View {
    let my: MyDockSettings
    let entries: [DockEntry]
    let side: Double
    /// The icon under the mouse.
    var over: UUID?
    /// The icon of an app that opens.
    var opening: UUID?
    var motion = TileMotion()
    /// Without movement: calm mode, or a Mac set to reduce motion.
    var still = true
    /// The mouse is on the bar, beside the icons.
    var isLit = false
    /// The icon that is dragged: its place stays open, the icon itself is with the mouse.
    var lifted: UUID?
    var empty = L("Empty: add apps.")

    /// How big an icon can be so the whole bar fits.
    static func fit(_ my: MyDockSettings, in room: CGSize, most: Double) -> Double {
        // How long the bar is, counted in icons.
        let units = max(1, my.entries.reduce(0.6) { sum, entry in
            let long: Double
            switch entry.space {
            case .space: long = 0.5
            case .line: long = 0.12
            case .label: long = MyDock.labelWidth(entry.name, size: 48) / 48
            case nil: long = 1
            }
            return sum + long + my.spacing
        })
        return min(my.iconSize * most, room.width / units, room.height / (my.showsNames ? 1.9 : 1.45))
    }

    /// Where each tile starts and ends at rest, and how long the bar is.
    static func spots(_ entries: [DockEntry], side: Double, spacing: Double) -> (tiles: [ClosedRange<Double>], length: Double) {
        var at = side * 0.25, spots: [ClosedRange<Double>] = []
        for entry in entries {
            let long: Double
            switch entry.space {
            case .label: long = ceil((entry.name as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: labelFont(side), weight: .semibold)]).width)
            case .line: long = 4 * side / 34
            case .space: long = side / 2
            case nil: long = side
            }
            spots.append(at...(at + long))
            at += long + side * spacing
        }
        return (spots, at - (entries.isEmpty ? 0 : side * spacing) + side * 0.25)
    }

    /// What is at a place along the bar. The room between two icons belongs to the nearest one; only the ends, the
    /// spaces, lines and labels are the bar.
    static func part(at x: Double, entries: [DockEntry], side: Double, spacing: Double) -> StagePart {
        let spots = spots(entries, side: side, spacing: spacing).tiles
        guard let first = spots.first, let last = spots.last, x >= first.lowerBound, x <= last.upperBound else { return .bar }
        func away(_ spot: ClosedRange<Double>) -> Double { max(spot.lowerBound - x, x - spot.upperBound, 0) }
        guard let index = spots.indices.min(by: { away(spots[$0]) < away(spots[$1]) }), entries[index].space == nil else { return .bar }
        return .icon(entries[index].id)
    }

    /// The tile at a place, also a space, a line or a label; nil at the ends of the bar and between two of those.
    static func entry(at x: Double, entries: [DockEntry], side: Double, spacing: Double) -> UUID? {
        if case .icon(let id) = part(at: x, entries: entries, side: side, spacing: spacing) { return id }
        return zip(spots(entries, side: side, spacing: spacing).tiles, entries).first { $0.0.contains(x) }?.1.id
    }

    /// The order after a tile is dragged to `x`: the place where its middle is nearest to the mouse.
    static func moved(_ entries: [DockEntry], _ id: UUID, to x: Double, side: Double, spacing: Double) -> [DockEntry] {
        guard let from = entries.firstIndex(where: { $0.id == id }) else { return entries }
        var others = entries
        let entry = others.remove(at: from)
        let own = spots([entry], side: side, spacing: spacing).tiles[0], half = (own.upperBound - own.lowerBound) / 2
        let rest = spots(others, side: side, spacing: spacing).tiles
        let starts = rest.map(\.lowerBound) + [(rest.last?.upperBound ?? 0) + side * spacing]
        let place = starts.indices.min { abs(starts[$0] + half - x) < abs(starts[$1] + half - x) } ?? from
        others.insert(entry, at: place)
        return others
    }

    private static func labelFont(_ side: Double) -> Double { max(10 * side / 34, 7) }

    private func pose(_ index: Int, _ at: Int?) -> (scale: Double, motion: TileMotion) {
        guard let at, my.magnifies else { return (1, TileMotion()) }
        // As in My Dock: without movement only the effects that stay in their place.
        let effect = still && my.hover != .glow ? HoverEffect.magnify : my.hover
        return effect.pose(distance: Double(abs(index - at)))
    }

    var body: some View {
        let scale = side / 34
        let dark = DockBackground.isDark(my.theme)
        let open = Set(OpenApps.list.compactMap(\.path))
        let at = over.flatMap { id in entries.firstIndex { $0.id == id } }
        let corner = min(side * 0.38 * my.roundness, side * 0.68)
        HStack(alignment: .bottom, spacing: side * my.spacing) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                if entry.space != nil {
                    space(entry, scale, dark).opacity(entry.id == lifted ? 0.5 : 1)
                } else {
                    let pose = pose(index, at)
                    icon(entry, dark).opacity(entry.id == lifted ? 0 : 1)
                        .frame(width: side * pose.scale, height: side * pose.scale)
                        .moved(entry.id == opening ? motion : pose.motion, size: side)
                        .frame(height: side, alignment: .bottom)
                        .overlay(alignment: .bottom) {
                            if let path = entry.path, open.contains(path) {
                                RunningMark(style: my.dots, size: side, edge: .bottom, dark: dark, accent: Color(hex: my.accent))
                                    .fixedSize().frame(width: 0, height: 0).offset(y: my.dots.middle(size: side, names: my.showsNames))
                            }
                        }
                        // No effect under the mouse: then a little lighter, so you see which one you have.
                        .brightness(index == at && !my.magnifies ? 0.12 : 0)
                        .padding(.bottom, my.showsNames ? my.dots.nameGap(size: side) + max(6, side * 0.2) + 3 : 0)
                        .overlay(alignment: .bottom) {
                            if my.showsNames {
                                Text(entry.title).font(.system(size: max(6, side * 0.2), weight: .medium)).lineLimit(1)
                                    .foregroundColor(dark ? .white : .black.opacity(0.8)).frame(width: side * (1 + my.spacing) - 1)
                            }
                        }
                        .explained(entry.title)
                }
            }
            if entries.isEmpty {
                Text(empty).font(.callout).foregroundColor(dark ? .white.opacity(0.7) : .black.opacity(0.6)).frame(height: 34)
            }
        }
        .animation(still ? nil : my.movement.animation(normal: .spring(response: 0.25, dampingFraction: 0.75)), value: over)
        .padding(.horizontal, side * 0.25).padding(.top, side * 0.16).padding(.bottom, my.showsNames ? side * 0.16 : my.dots.room(size: side))
        .background(MyDockBackground(my: my, corner: corner))
        .overlay { if isLit { RoundedRectangle(cornerRadius: corner + 2, style: .continuous).strokeBorder(Color.accent, lineWidth: 2).padding(-3) } }
        .padding(.vertical, 4)
    }

    @ViewBuilder func icon(_ entry: DockEntry, _ dark: Bool) -> some View {
        if entry.isTrash {
            TrashIcon()
        } else if let place = entry.place {
            AppIcon(path: place).opacity(Places.isFolder(place) ? 1 : 0.35)
        } else if let path = entry.path {
            AppIcon(path: path).opacity(Apps.exists(path) ? 1 : 0.35)
        } else {
            FolderIcon(entry: entry, side: side, dark: dark)
        }
    }

    @ViewBuilder private func space(_ entry: DockEntry, _ scale: Double, _ dark: Bool) -> some View {
        Group {
            switch entry.space {
            case .label: Text(entry.name).font(.system(size: Self.labelFont(side), weight: .semibold)).lineLimit(1).fixedSize().foregroundColor(dark ? .white.opacity(0.85) : .black.opacity(0.7))
            case .line: Rectangle().fill((dark ? Color.white : Color.black).opacity(0.3)).frame(width: max(2 * scale, 1), height: 24 * scale)
            default: Color.clear
            }
        }
        .frame(width: entry.space == .line ? 4 * scale : entry.space == .label ? nil : side / 2, height: side)
        .padding(.bottom, my.showsNames ? my.dots.nameGap(size: side) + max(6, side * 0.2) + 3 : 0)
        .explained(entry.title)
    }
}

/// The result of "Tidy up": smaller until all of it fits, so nothing falls off without a sign.
struct TidiedDock: View {
    @ObservedObject var settings: AppSettings
    let entries: [DockEntry]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach([34.0, 28, 22, 17, 13], id: \.self) { row($0) }
            VStack(spacing: 2) {
                ScrollView(.horizontal, showsIndicators: false) { row(17) }.frame(maxWidth: .infinity)
                Text(L("Scroll sideways to see the rest.")).font(.caption).foregroundColor(.quiet)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 62)
        .accessibilityHidden(true)
    }

    private func row(_ side: Double) -> some View {
        DockRow(my: settings.values.myDock, entries: entries, side: side, empty: L("Empty: tick something to keep."))
    }
}
