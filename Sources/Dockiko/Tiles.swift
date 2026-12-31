import AppKit
import SwiftUI

// Choices that show what they do: a tile with a small picture instead of a word in a menu. With the mouse over it the
// tile plays, and your Dock at the top of the window shows it too. Nothing changes until you click.

/// What the mouse is over in the window, for the Dock at the top.
final class Trying: ObservableObject {
    static let shared = Trying()

    /// What the Dock at the top plays to show a choice.
    enum Show { case look, mouse, open }

    struct Offer: Identifiable {
        let id: String
        let text: String
        let show: Show
        let change: (inout MyDockSettings) -> Void
    }

    @Published private(set) var offer: Offer?

    func enter(_ new: Offer) { offer = new }
    /// Only the tile that is shown can stop it: the mouse may already be over the next one.
    func leave(_ id: String) { if offer?.id == id { offer = nil } }

    /// My Dock with the choice under the mouse.
    func shown(_ my: MyDockSettings) -> MyDockSettings {
        guard let offer else { return my }
        var copy = my
        offer.change(&copy)
        return copy
    }
}

/// One choice. `picture` gets whether it plays: only while the mouse is over it, and never in calm mode or with less motion.
struct ChoiceTile<Picture: View>: View {
    let id: String
    let title: String
    let isOn: Bool
    /// What the line under the Dock says; nil: that you see this choice.
    var says: String?
    var show = Trying.Show.look
    var height = 58.0
    var change: (inout MyDockSettings) -> Void = { _ in }
    let pick: () -> Void
    @ViewBuilder let picture: (Bool) -> Picture
    @Local private var isOver = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: pick) {
            VStack(spacing: 4) {
                // On top of the tile: a picture that gets wider never makes the tile wider.
                Color.clear.frame(height: height)
                    .overlay(picture(isOver && !reduceMotion && !AppSettings.shared.values.calm))
                    .background(Color(hex: 0x8A8FA8).opacity(0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(isOn ? Color.accent : Color.primary.opacity(isOver ? 0.35 : 0.12), lineWidth: isOn ? 3 : 1))
                Text(title).font(.caption.weight(isOn ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            isOver = inside
            if inside { Trying.shared.enter(.init(id: id, text: says ?? L("This is “%@”. Click to choose it.", title), show: show, change: change)) }
            else { Trying.shared.leave(id) }
        }
        .onDisappear { Trying.shared.leave(id) }
        .accessibilityLabel(title).accessibilityHint(says ?? "").accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Tiles next to each other, as many as fit.
struct TileGrid<Tiles: View>: View {
    var width = 92.0
    @ViewBuilder let tiles: Tiles
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: width, maximum: 160), spacing: 10)], alignment: .leading, spacing: 10) { tiles }
    }
}

// MARK: - The pictures

extension OpenEffect {
    /// The movement when an app opens, step by step: where to, how, and how long.
    var steps: [(TileMotion, Animation, Double)] {
        let rest = TileMotion()
        switch self {
        case .none: return []
        case .bounce:
            return [(TileMotion(lift: 0.45), .easeOut(duration: 0.18), 0.18), (rest, .easeIn(duration: 0.18), 0.18),
                    (TileMotion(lift: 0.28), .easeOut(duration: 0.15), 0.15), (rest, .easeIn(duration: 0.15), 0.15),
                    (TileMotion(lift: 0.12), .easeOut(duration: 0.1), 0.1), (rest, .easeIn(duration: 0.1), 0.1)]
        case .hop:
            return [(TileMotion(lift: 0.9), .easeOut(duration: 0.24), 0.24), (rest, .interpolatingSpring(stiffness: 220, damping: 10), 0.6)]
        case .pop:
            return [(TileMotion(scale: 1.4), .easeOut(duration: 0.14), 0.14), (rest, .interpolatingSpring(stiffness: 280, damping: 8), 0.6)]
        case .wiggle:
            return [-12.0, 12, -9, 9, -5, 5, 0].map { (TileMotion(angle: $0), .easeInOut(duration: 0.07), 0.07) }
        case .glow:
            return [(TileMotion(glow: 1), .easeOut(duration: 0.25), 0.25), (TileMotion(glow: 0.25), .easeIn(duration: 0.35), 0.35),
                    (TileMotion(glow: 1), .easeOut(duration: 0.25), 0.25), (rest, .easeIn(duration: 0.5), 0.5)]
        }
    }

    /// Plays it again and again, until the task that asked for it stops.
    @MainActor func play(_ set: (TileMotion) -> Void) async {
        guard !steps.isEmpty else { return }
        while !Task.isCancelled {
            for (motion, animation, seconds) in steps {
                withAnimation(animation) { set(motion) }
                guard await Self.wait(seconds) else { return }
            }
            guard await Self.wait(0.6) else { return }
        }
    }

    /// False when the task was stopped meanwhile.
    static func wait(_ seconds: Double) async -> Bool {
        do { try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)); return true } catch { return false }
    }

    /// How it looks halfway, for a picture that stands still.
    fileprivate var still: TileMotion {
        switch self {
        case .bounce: return TileMotion(lift: 0.28)
        case .hop: return TileMotion(lift: 0.55)
        case .pop: return TileMotion(scale: 1.35)
        case .wiggle: return TileMotion(angle: -12)
        case .glow: return TileMotion(glow: 1)
        case .none: return TileMotion()
        }
    }
}

extension View {
    /// Up, turned, bigger or with a light, as an icon in My Dock at the bottom of the screen.
    func moved(_ motion: TileMotion, size: Double) -> some View {
        shadow(color: Color(hex: 0xFFD36A).opacity(motion.glow), radius: size * 0.2 * motion.glow)
            .shadow(color: Color(hex: 0xFF9A3D).opacity(motion.glow * 0.8), radius: size * 0.45 * motion.glow)
            .scaleEffect(motion.scale, anchor: .bottom)
            .rotationEffect(.degrees(motion.angle))
            .offset(y: -size * motion.lift)
    }
}

/// A few of your own apps for the pictures.
enum PictureApps {
    static func paths(_ my: MyDockSettings) -> [String] {
        let own = my.entries.compactMap(\.path).filter(Apps.exists)
        let more = ["/System/Library/CoreServices/Finder.app", "/System/Applications/Calendar.app", "/System/Applications/Music.app",
                    "/System/Applications/Mail.app", "/System/Applications/Notes.app"].filter { !own.contains($0) && Apps.exists($0) }
        return Array((own + more).prefix(5))
    }
}

/// What icons do under the mouse. Standing still, the mouse is over the middle one.
struct HoverPicture: View {
    let effect: HoverEffect
    let paths: [String]
    let plays: Bool
    @Local private var at = 2
    /// Icons that grow push the others aside: a little smaller, so all of them stay in the tile.
    private var side: Double { effect == .magnify ? 11 : 14 }

    var body: some View {
        HStack(alignment: .bottom, spacing: 2.5) {
            ForEach(Array(paths.enumerated()), id: \.offset) { index, path in
                let pose = effect.pose(distance: Double(abs(index - at)))
                AppIcon(path: path).frame(width: side * pose.scale, height: side * pose.scale).moved(pose.motion, size: side)
            }
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.75), value: at)
        .frame(height: 40, alignment: .bottom)
        .task(id: plays) {
            guard plays else { at = 2; return }
            while !Task.isCancelled {
                for n in 0..<max(paths.count, 1) {
                    at = n
                    guard await OpenEffect.wait(0.28) else { return }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// What an icon does when its app opens.
struct OpenPicture: View {
    let effect: OpenEffect
    let path: String
    let plays: Bool
    @Local private var motion = TileMotion()

    var body: some View {
        let side = 24.0
        ZStack(alignment: .bottom) {
            // Where it came from, while it stands still.
            if !plays && effect.moves { AppIcon(path: path).frame(width: side, height: side).opacity(0.25) }
            AppIcon(path: path).frame(width: side, height: side).moved(plays ? motion : effect.still, size: side)
        }
        .frame(height: 46, alignment: .bottom)
        .task(id: plays) {
            motion = TileMotion()
            if plays { await effect.play { motion = $0 } }
        }
        .accessibilityHidden(true)
    }
}

/// A movement as a line, and an icon that makes it.
struct MovementTilePicture: View {
    let movement: Movement
    let path: String
    let plays: Bool
    @Local private var isThere = false

    var body: some View {
        VStack(spacing: 2) {
            MovementLine(movement: movement).frame(width: 60, height: 34)
            AppIcon(path: path).frame(width: 14, height: 14)
                .frame(width: 60, alignment: isThere ? .trailing : .leading)
                .animation(movement.animation(normal: .spring(response: 0.25, dampingFraction: 0.75)), value: isThere)
        }
        .task(id: plays) {
            guard plays else { isThere = false; return }
            while !Task.isCancelled {
                isThere.toggle()
                guard await OpenEffect.wait(max(0.5, movement.hasTime ? movement.duration : 0) + 0.35) else { return }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A mark under one of your apps, bigger than in the Dock so you can see it well.
struct MarkPicture: View {
    let style: DotStyle
    let path: String
    let accent: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let side = 30.0
        AppIcon(path: path).frame(width: side, height: side)
            .overlay(alignment: .bottom) {
                RunningMark(style: style, size: 44, edge: .bottom, dark: scheme == .dark, accent: accent)
                    .fixedSize().frame(width: 0, height: 0).offset(y: 9)
            }
            .padding(.bottom, 13)
            .accessibilityHidden(true)
    }
}

/// A small screen with a Dock at one side.
struct EdgePicture: View {
    let edge: DockEdge

    var body: some View {
        let alignment: Alignment = edge == .bottom ? .bottom : edge == .left ? .leading : .trailing
        let dots = ForEach(0..<4, id: \.self) { _ in RoundedRectangle(cornerRadius: 1.5).fill(.white).frame(width: 5, height: 5) }
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(LinearGradient(colors: [Color(hex: 0x7F8CE0), Color(hex: 0xC79ADB)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(alignment: alignment) {
                Group { if edge == .bottom { HStack(spacing: 2) { dots } } else { VStack(spacing: 2) { dots } } }
                    .padding(2.5).background(RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0xFF8236))).padding(2)
            }
            .frame(width: 68, height: 42)
            .accessibilityHidden(true)
    }
}

/// Colours and lines behind a see-through bar, so you can tell one kind of glass from the other.
struct GlassPicture: View, Equatable {
    let glass: DockGlass

    private var stripes: some View {
        HStack(spacing: 5) {
            ForEach([0xFF8236, 0x4DA3FF, 0x5EC98A, 0xE05C9A, 0xFFC83D, 0x7F6BE8], id: \.self) { Capsule().fill(Color(hex: UInt32($0))).frame(width: 8) }
        }
        .rotationEffect(.degrees(24)).scaleEffect(1.5)
    }

    var body: some View {
        var my = MyDockSettings()
        (my.theme, my.glass, my.border, my.shadow) = (.glass, glass, 0, 0.4)
        let bar = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return ZStack {
            stripes
            // The blur of a real bar looks through the whole window, so in the window the lines themselves are blurred.
            if glass == .blur {
                stripes.blur(radius: 7).overlay(Color(nsColor: .windowBackgroundColor).opacity(0.45)).mask(bar.frame(width: 66, height: 30))
            } else { Color.clear.frame(width: 66, height: 30).background(MyDockBackground(my: my, corner: 10)) }
        }
        .accessibilityHidden(true)
    }
}
