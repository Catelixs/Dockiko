import AppKit

/// What lies in the Trash of My Dock: drawn by Dockiko, every piece with its own shape, colour, size and turn.
/// The same `seed` always gives the same mix, so a bin that fills up keeps what was in it.
struct Rubbish {
    enum Kind: CaseIterable { case ball, news, note, photo, envelope, receipt, sweet, apple, cup, plane }
    struct Piece { let kind: Kind; let at: CGPoint; let size, turn: Double; let colour: Int }

    private(set) var luck: Luck
    init(seed: UInt64) { luck = Luck(seed: seed) }

    /// A pile from the bottom of the bin to `top` (0 to 1): the lowest ones first, whatever the height is.
    mutating func pile(top: Double) -> [Piece] {
        var pieces: [Piece] = [], y = 0.15
        var bag: [Kind] = []
        while y < 0.8 {
            // The bin gets wider at the top.
            let wide = 0.29 + (y - 0.1) * 0.12
            var x = 0.5 - wide + luck.next(0, 0.09)
            while x < 0.5 + wide + 0.03 {
                // Every kind comes by before one comes back.
                if bag.isEmpty { bag = Kind.allCases + [.ball, .ball, .news]; for n in bag.indices { bag.swapAt(n, luck.pick(bag.count)) } }
                let size = luck.next(0.17, 0.27)
                pieces.append(Piece(kind: bag.removeLast(), at: CGPoint(x: x, y: y + luck.next(-0.03, 0.03)), size: size, turn: luck.next(-2.6, 2.6), colour: luck.pick(100)))
                x += size * luck.next(0.62, 0.85)
            }
            y += luck.next(0.09, 0.115)
        }
        return pieces.filter { $0.at.y < top }
    }

    /// Bigger pieces that stick out over the edge.
    mutating func heap() -> [Piece] {
        let kinds: [Kind] = [.cup, .plane, .envelope, .photo, .news, .note, .sweet, .ball]
        let first = luck.pick(kinds.count)
        return (0..<4).map { n in
            Piece(kind: kinds[(first + n * 3) % kinds.count], at: CGPoint(x: 0.27 + Double(n) * 0.155, y: (n % 3 == 0 ? 0.835 : 0.868) + luck.next(-0.012, 0.012)),
                  size: luck.next(0.18, 0.205), turn: luck.next(-0.7, 0.7), colour: luck.pick(100))
        }
    }

    // MARK: Drawing, from the bottom left

    private static let bright: [UInt32] = [0xFFC93F, 0x5BAEF5, 0xFF7D5C, 0x63C98B, 0xF27BA5, 0x9B83EE, 0x38C2BE, 0xFFA23E]
    private static let papers: [UInt32] = [0xFAF7F0, 0xF1E6CE, 0xFFFFFF, 0xE6EDF4, 0xFFC93F, 0x8CC8F7, 0xFBB3A0, 0xAFE0BD, 0xF6B5CE, 0xC9BCF5]

    mutating func draw(_ piece: Piece, in cg: CGContext) {
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.translateBy(x: piece.at.x, y: piece.at.y)
        cg.rotate(by: piece.turn)
        cg.scaleBy(x: piece.size, y: piece.size)
        cg.setShadow(offset: CGSize(width: 0, height: -3), blur: 7, color: NSColor.black.withAlphaComponent(0.45).cgColor)
        cg.beginTransparencyLayer(auxiliaryInfo: nil)
        defer { cg.endTransparencyLayer() }
        let bright = Self.bright[piece.colour % Self.bright.count], other = Self.bright[(piece.colour + 3) % Self.bright.count]
        let paper = Self.papers[piece.colour % Self.papers.count]
        switch piece.kind {
        case .ball: ball(cg, paper)
        case .news: news(cg)
        case .note: note(cg, bright)
        case .photo: photo(cg, bright, other)
        case .envelope: envelope(cg, piece.colour % 2 == 0 ? 0xD9B27C : paper, bright)
        case .receipt: receipt(cg)
        case .sweet: sweet(cg, bright)
        case .apple: apple(cg, piece.colour % 2 == 0 ? 0xE5483F : 0x7DBB42)
        case .cup: cup(cg, bright)
        case .plane: plane(cg, paper)
        }
    }

    private func fill(_ cg: CGContext, _ colour: UInt32, _ points: [(Double, Double)], alpha: Double = 1) {
        cg.setFillColor(red: Double(colour >> 16 & 255) / 255, green: Double(colour >> 8 & 255) / 255, blue: Double(colour & 255) / 255, alpha: alpha)
        cg.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        cg.fillPath()
    }

    private func box(_ cg: CGContext, _ colour: UInt32, _ x: Double, _ y: Double, _ w: Double, _ h: Double, alpha: Double = 1) {
        fill(cg, colour, [(x, y), (x + w, y), (x + w, y + h), (x, y + h)], alpha: alpha)
    }

    private func round(_ cg: CGContext, _ colour: UInt32, _ x: Double, _ y: Double, _ w: Double, _ h: Double) {
        cg.setFillColor(red: Double(colour >> 16 & 255) / 255, green: Double(colour >> 8 & 255) / 255, blue: Double(colour & 255) / 255, alpha: 1)
        cg.fillEllipse(in: CGRect(x: x, y: y, width: w, height: h))
    }

    /// Crumpled: an uneven edge, and two rings of folds that each catch the light in their own way.
    private mutating func ball(_ cg: CGContext, _ colour: UInt32) {
        var ring: [[(Double, Double)]] = []
        for (many, from, to) in [(14, 0.4, 0.5), (7, 0.18, 0.32)] {
            var points: [(Double, Double)] = []
            for n in 0..<many {
                let angle = (Double(n) + luck.next(-0.3, 0.3)) / Double(many) * 2 * .pi, far = luck.next(from, to)
                points.append((cos(angle) * far, sin(angle) * far))
            }
            ring.append(points)
        }
        let outer = ring[0], inner = ring[1], middle = (luck.next(-0.08, 0.08), luck.next(-0.08, 0.08))
        fill(cg, colour, outer)
        for n in 0..<7 {
            let a = inner[n], b = inner[(n + 1) % 7], one = outer[2 * n], two = outer[2 * n + 1], three = outer[(2 * n + 2) % 14]
            for fold in [[a, one, two], [a, two, b], [b, two, three], [a, b, middle]] {
                let light = luck.next(-0.3, 0.22)
                fill(cg, light > 0 ? 0xFFFFFF : 0x000000, fold, alpha: abs(light))
            }
        }
    }

    /// A page with a headline, lines and a picture, with a fold.
    private func news(_ cg: CGContext) {
        fill(cg, 0xECE9E2, [(-0.42, -0.5), (0.36, -0.46), (0.42, 0.44), (0.05, 0.5), (-0.38, 0.45)])
        box(cg, 0x3A3A3E, -0.32, 0.28, 0.62, 0.09)
        box(cg, 0x8C96A3, -0.32, -0.08, 0.28, 0.28)
        for n in 0..<8 { box(cg, 0x8B8983, n < 4 ? 0.02 : -0.32, 0.17 - Double(n) * 0.075, n < 4 ? 0.28 : 0.6, 0.03) }
        fill(cg, 0x000000, [(0.05, 0.5), (0.42, 0.44), (0.36, -0.46), (0.0, -0.48)], alpha: 0.13)
    }

    private func note(_ cg: CGContext, _ colour: UInt32) {
        fill(cg, colour, [(-0.38, -0.38), (0.18, -0.4), (0.4, -0.16), (0.38, 0.4), (-0.4, 0.38)])
        fill(cg, 0xFFFFFF, [(0.18, -0.4), (0.4, -0.16), (0.16, -0.12)], alpha: 0.6)
        for n in 0..<3 { box(cg, 0x000000, -0.26, 0.18 - Double(n) * 0.15, [0.5, 0.42, 0.3][n], 0.045, alpha: 0.38) }
    }

    /// White edge, a sky, a sun and a hill.
    private func photo(_ cg: CGContext, _ sky: UInt32, _ hill: UInt32) {
        box(cg, 0xFFFFFF, -0.46, -0.38, 0.92, 0.76)
        box(cg, sky, -0.39, -0.24, 0.78, 0.55)
        round(cg, 0xFFF3C4, 0.08, 0.05, 0.18, 0.18)
        fill(cg, hill, [(-0.39, -0.24), (-0.39, -0.04), (-0.15, 0.14), (0.08, -0.08), (0.22, 0.02), (0.39, -0.12), (0.39, -0.24)])
    }

    private func envelope(_ cg: CGContext, _ colour: UInt32, _ seal: UInt32) {
        box(cg, colour, -0.5, -0.32, 1, 0.64)
        fill(cg, 0x000000, [(-0.5, -0.32), (0, 0.06), (0.5, -0.32)], alpha: 0.1)
        fill(cg, 0x000000, [(-0.5, 0.32), (0, -0.1), (0.5, 0.32)], alpha: 0.2)
        fill(cg, colour, [(-0.5, 0.32), (0, -0.05), (0.5, 0.32)])
        round(cg, seal, -0.09, -0.12, 0.18, 0.18)
    }

    /// Long and small, torn off at the end.
    private func receipt(_ cg: CGContext) {
        fill(cg, 0xFCFCFA, [(-0.2, 0.5), (0.2, 0.5), (0.24, 0.05), (0.18, -0.44), (0.11, -0.5), (0.04, -0.44), (-0.04, -0.5), (-0.11, -0.44), (-0.2, -0.5), (-0.16, 0.05)])
        for n in 0..<7 { box(cg, 0x77777C, -0.12, 0.38 - Double(n) * 0.1, n % 3 == 0 ? 0.24 : 0.15, 0.035) }
        box(cg, 0x2E2E33, -0.12, -0.36, 0.25, 0.07)
    }

    /// A sweet in its paper, with stripes and two twisted ends.
    private func sweet(_ cg: CGContext, _ colour: UInt32) {
        for side in [-1.0, 1.0] { fill(cg, colour, [(side * 0.2, 0), (side * 0.5, 0.2), (side * 0.43, 0), (side * 0.5, -0.2)]) }
        round(cg, colour, -0.27, -0.2, 0.54, 0.4)
        cg.saveGState()
        cg.addEllipse(in: CGRect(x: -0.27, y: -0.2, width: 0.54, height: 0.4))
        cg.clip()
        for n in 0..<3 { let x = -0.24 + Double(n) * 0.19; fill(cg, 0xFFFFFF, [(x, -0.2), (x + 0.08, -0.2), (x + 0.16, 0.2), (x + 0.08, 0.2)], alpha: 0.85) }
        cg.restoreGState()
    }

    private func apple(_ cg: CGContext, _ colour: UInt32) {
        box(cg, 0x6B4A2B, -0.02, 0.3, 0.05, 0.18)
        fill(cg, 0xF7EBC3, [(-0.2, 0.3), (0.2, 0.3), (0.09, 0.05), (0.08, -0.08), (0.2, -0.34), (-0.2, -0.34), (-0.08, -0.08), (-0.09, 0.05)])
        round(cg, colour, -0.28, 0.2, 0.56, 0.18)
        round(cg, colour, -0.25, -0.44, 0.5, 0.18)
        round(cg, 0x4A3020, -0.035, -0.06, 0.07, 0.12)
    }

    private func cup(_ cg: CGContext, _ colour: UInt32) {
        fill(cg, 0xFBFAF7, [(-0.2, -0.5), (0.2, -0.5), (0.29, 0.34), (-0.29, 0.34)])
        fill(cg, colour, [(-0.235, -0.2), (0.235, -0.2), (0.27, 0.16), (-0.27, 0.16)])
        fill(cg, 0x000000, [(0.05, -0.5), (0.2, -0.5), (0.29, 0.34), (0.08, 0.34)], alpha: 0.12)
        fill(cg, 0x4A4A50, [(-0.33, 0.32), (0.33, 0.32), (0.31, 0.41), (0.25, 0.5), (-0.25, 0.5), (-0.31, 0.41)])
    }

    private func plane(_ cg: CGContext, _ colour: UInt32) {
        fill(cg, colour, [(-0.5, 0.05), (0.5, 0.4), (-0.05, -0.12)])
        fill(cg, colour, [(0.5, 0.4), (0.05, -0.45), (-0.05, -0.12)])
        fill(cg, 0x000000, [(0.5, 0.4), (-0.17, -0.4), (-0.18, -0.02)], alpha: 0.32)
        fill(cg, 0x000000, [(0.5, 0.4), (0.05, -0.45), (-0.05, -0.12)], alpha: 0.12)
    }

    struct Luck {
        var seed: UInt64
        mutating func next(_ low: Double, _ high: Double) -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return low + (high - low) * Double(seed >> 33) / Double(1 << 31)
        }
        mutating func pick(_ many: Int) -> Int { min(many - 1, Int(next(0, Double(many)))) }
    }
}
