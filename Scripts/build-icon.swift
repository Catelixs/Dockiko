import AppKit

// App icon: a screen with a Dock of three apps, white with a soft cream gradient, on a warm tile from yellow to orange.
let out = URL(fileURLWithPath: CommandLine.arguments[1])
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func c(_ h: UInt32, _ a: Double = 1) -> CGColor {
    CGColor(srgbRed: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255, alpha: a)
}
func grad(_ cols: [CGColor]) -> CGGradient { CGGradient(colorsSpace: space, colors: cols as CFArray, locations: nil)! }
func rr(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> CGPath {
    CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
}

func draw(_ px: Int) -> CGImage {
    let g = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Drawn with y going down, in a square of 1024.
    g.translateBy(x: 0, y: Double(px)); g.scaleBy(x: Double(px) / 1024, y: -Double(px) / 1024)
    let unit = Double(px) / 1024

    // The tile: three steps from yellow to orange, a warm glow top left, a touch of pink bottom right.
    let tile = rr(100, 100, 824, 824, 186)
    g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: -10 * unit), blur: 30 * unit, color: c(0x7A2A00, 0.35))
    g.addPath(tile); g.setFillColor(c(0xFF9A3D)); g.fillPath(); g.restoreGState()
    g.saveGState(); g.addPath(tile); g.clip()
    g.drawLinearGradient(grad([c(0xFFBE34), c(0xFF8236), c(0xEE4A36)]), start: CGPoint(x: 100, y: 100), end: CGPoint(x: 924, y: 924), options: [])
    g.drawRadialGradient(grad([c(0xFFE27A, 0.35), c(0xFFE27A, 0)]), startCenter: CGPoint(x: 260, y: 200), startRadius: 0,
                         endCenter: CGPoint(x: 260, y: 200), endRadius: 650, options: [])
    g.drawRadialGradient(grad([c(0xD93A6A, 0.40), c(0xD93A6A, 0)]), startCenter: CGPoint(x: 900, y: 940), startRadius: 0,
                         endCenter: CGPoint(x: 900, y: 940), endRadius: 520, options: [])
    g.restoreGState()

    // Frosted glass inside the screen.
    let inside = rr(288, 308, 448, 388, 70)
    g.saveGState(); g.addPath(inside); g.clip()
    g.drawLinearGradient(grad([c(0xFFFFFF, 0.36), c(0xFFFFFF, 0.14)]), start: CGPoint(x: 0, y: 308), end: CGPoint(x: 0, y: 696), options: [])
    g.restoreGState()
    g.addPath(inside); g.setStrokeColor(c(0xFFFFFF, 0.55)); g.setLineWidth(4); g.strokePath()

    // The screen and its Dock, white to cream, with a soft shadow.
    g.saveGState(); g.setShadow(offset: CGSize(width: 0, height: -10 * unit), blur: 26 * unit, color: c(0x8A2E00, 0.32))
    g.beginTransparencyLayer(auxiliaryInfo: nil)
    g.setStrokeColor(c(0xFFFFFF)); g.setFillColor(c(0xFFFFFF)); g.setLineWidth(52); g.setLineJoin(.round)
    g.addPath(rr(262, 282, 500, 440, 92)); g.strokePath()
    g.addPath(rr(340, 572, 344, 84, 42)); g.fillPath()
    g.setBlendMode(.clear)
    for i in 0..<3 { g.addPath(rr(394 + Double(i) * 88, 594, 60, 40, 14)); g.fillPath() }
    g.setBlendMode(.sourceAtop)
    g.drawLinearGradient(grad([c(0xFFFFFF), c(0xFFF4E6), c(0xFFDCC0)]), start: CGPoint(x: 300, y: 260), end: CGPoint(x: 700, y: 760),
                         options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    g.endTransparencyLayer(); g.restoreGState()
    return g.makeImage()!
}

for s in [16, 32, 128, 256, 512] {
    for k in [1, 2] {
        let data = NSBitmapImageRep(cgImage: draw(s * k)).representation(using: .png, properties: [:])!
        try data.write(to: out.appendingPathComponent("icon_\(s)x\(s)\(k == 2 ? "@2x" : "").png"))
    }
}
