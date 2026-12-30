import SwiftUI

// How My Dock moves: when an icon grows under the mouse, and when the bar slides away and comes back.

/// The shape of a movement. Springy is how Dockiko always moved.
enum MoveCurve: String, Codable, CaseIterable, Identifiable {
    case spring, ease, sine, exponential, back, elastic, bounce, none
    var id: String { rawValue }

    var title: String {
        switch self {
        case .spring: return L("Springy (normal)")
        case .ease: return L("Smooth")
        case .sine: return L("Soft")
        case .exponential: return L("Swift")
        case .back: return L("Overshoot")
        case .elastic: return L("Elastic")
        case .bounce: return L("Bouncing")
        case .none: return L("No movement")
        }
    }

    /// Its shape at the start, from 0 to 1. The end and "both" are the same shape turned around.
    fileprivate func begin(_ t: Double, strength: Double) -> Double {
        switch self {
        case .spring, .none: return t
        case .ease: return pow(t, strength)
        case .sine: return 1 - cos(t * .pi / 2)
        case .exponential: return t <= 0 ? 0 : pow(2, 10 * t - 10)
        case .back: return 2.70158 * t * t * t - 1.70158 * t * t
        case .elastic: return t <= 0 ? 0 : t >= 1 ? 1 : -pow(2, 10 * t - 10) * sin((t * 10 - 10.75) * 2 * .pi / 3)
        case .bounce: return 1 - Self.bounces(1 - t)
        }
    }

    private static func bounces(_ t: Double) -> Double {
        let n = 7.5625, d = 2.75
        if t < 1 / d { return n * t * t }
        if t < 2 / d { let t = t - 1.5 / d; return n * t * t + 0.75 }
        if t < 2.5 / d { let t = t - 2.25 / d; return n * t * t + 0.9375 }
        let t = t - 2.625 / d
        return n * t * t + 0.984375
    }
}

/// Where the special part of a movement is.
enum MoveSide: String, Codable, CaseIterable, Identifiable {
    case end, start, both
    var id: String { rawValue }
    var title: String {
        switch self {
        case .end: return L("At the end")
        case .start: return L("At the start")
        case .both: return L("Both")
        }
    }
}

struct Movement: Codable, Equatable, Hashable {
    static let durations = 0.05...2.0
    static let strengths = 1.0...6.0

    var curve = MoveCurve.spring
    var side = MoveSide.end
    /// Seconds.
    var duration = 0.4
    /// Only for Smooth: 1 is even all the way, higher is a bigger difference between slow and fast.
    var strength = 2.0

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self), d = Movement()
        curve = c.value(.curve, d.curve)
        side = c.value(.side, d.side)
        duration = MyDockSettings.clamp(c.value(.duration, d.duration), Self.durations, else: d.duration)
        strength = MyDockSettings.clamp(c.value(.strength, d.strength), Self.strengths, else: d.strength)
    }

    var hasTime: Bool { curve != .spring && curve != .none }

    /// How far the movement is at a moment: both from 0 to 1, though it may go past 1 on the way.
    func progress(_ time: Double) -> Double {
        let t = min(max(time, 0), 1)
        func start(_ t: Double) -> Double { curve.begin(t, strength: strength) }
        switch side {
        case .start: return start(t)
        case .end: return 1 - start(1 - t)
        case .both: return t < 0.5 ? start(2 * t) / 2 : 1 - start(2 - 2 * t) / 2
        }
    }

    /// `normal` is what this part of My Dock does by itself.
    func animation(normal: Animation) -> Animation? {
        switch curve {
        case .spring: return normal
        case .none: return nil
        default: break
        }
        if #available(macOS 14, *) { return Animation(CurveAnimation(movement: self)) }
        // macOS 13 knows no movements of your own: the nearest one it has.
        switch curve {
        case .elastic, .bounce: return .interpolatingSpring(stiffness: 60 / max(duration * duration, 0.02), damping: 5 / max(duration, 0.1))
        case .back: return side == .start ? .timingCurve(0.36, 0, 0.66, -0.56, duration: duration)
            : side == .end ? .timingCurve(0.34, 1.56, 0.64, 1, duration: duration) : .timingCurve(0.68, -0.6, 0.32, 1.6, duration: duration)
        default: return side == .start ? .easeIn(duration: duration) : side == .end ? .easeOut(duration: duration) : .easeInOut(duration: duration)
        }
    }
}

@available(macOS 14, *)
private struct CurveAnimation: CustomAnimation {
    let movement: Movement
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        time >= movement.duration ? nil : value.scaled(by: movement.progress(time / movement.duration))
    }
}

/// The movement as a small line: from the bottom left (start) to the top right (there).
struct MovementLine: View {
    let movement: Movement

    /// Springy and "no movement" have no time of their own: a line that shows what they do.
    private func progress(_ t: Double) -> Double {
        switch movement.curve {
        case .spring: return 1 - exp(-7 * t) * (cos(9 * t) + 0.78 * sin(9 * t))
        case .none: return t < 0.5 ? 0 : 1
        default: return movement.progress(t)
        }
    }

    var body: some View {
        Canvas { context, size in
            var line = Path()
            for n in 0...60 {
                let t = Double(n) / 60, y = progress(t)
                let at = CGPoint(x: 5 + t * (size.width - 10), y: size.height * 0.76 - y * size.height * 0.52)
                if n == 0 { line.move(to: at) } else { line.addLine(to: at) }
            }
            context.stroke(line, with: .color(.accent), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }
}
