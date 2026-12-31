import AppKit
import CoreImage
import SwiftUI

// How full the Trash is, on its icon. macOS does not let Dockiko look inside the Trash, but it does tell how many things
// are in that folder and when that changes: no permission needed, no names seen, and nothing to check over and over.

enum TrashLevel: Int, CaseIterable {
    case empty, few, half, nearly, heaped

    init(count: Int) {
        switch count {
        case ..<1: self = .empty
        case ..<10: self = .few
        case ..<50: self = .half
        case ..<200: self = .nearly
        default: self = .heaped
        }
    }
}

final class TrashState: ObservableObject {
    static let shared = TrashState()
    /// How many files and folders are in the Trash of this Mac (not the ones on other disks).
    @Published private(set) var count = 0
    private var stream: FSEventStreamRef?

    var level: TrashLevel { TrashLevel(count: count) }

    /// The name with the number, for under the mouse.
    var title: String { count > 0 ? "\(L("Trash")) · \(count)" : L("Trash") }

    func refresh() {
        #if DEBUG
        // `--trash N`: as if there are N things in it, for pictures.
        if let at = CommandLine.arguments.firstIndex(of: "--trash"), let many = CommandLine.arguments.dropFirst(at + 1).first.flatMap({ Int($0) }) {
            if count != many { count = many }
            return
        }
        #endif
        watch()
        let found = Trash.url.map { Self.count(in: $0.path) } ?? 0
        if found != count {
            if found == 0 { TrashPicture.newMix() }
            count = found
        }
    }

    /// The size of a folder on a disk of macOS (APFS) is 32 bytes for each thing in it, and two for the folder itself.
    static func count(in folder: String) -> Int {
        var info = stat(), disk = statfs()
        guard stat(folder, &info) == 0, statfs(folder, &disk) == 0 else { return 0 }
        let kind = withUnsafeBytes(of: &disk.f_fstypename) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        guard kind == "apfs" else { return 0 }
        // The notes of Finder are no rubbish.
        let hidden = [".DS_Store", ".localized"].filter { var own = stat(); return lstat(folder + "/" + $0, &own) == 0 }.count
        return max(0, Int(info.st_size) / 32 - 2 - hidden)
    }

    /// macOS tells it when something in the Trash changes.
    private func watch() {
        guard stream == nil, let path = Trash.url?.path else { return }
        var context = FSEventStreamContext()
        let changed: FSEventStreamCallback = { _, _, _, _, _, _ in TrashState.shared.refresh() }
        guard let made = FSEventStreamCreate(nil, changed, &context, [path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
                                             0.5, FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone)) else { return }
        FSEventStreamSetDispatchQueue(made, .main)
        FSEventStreamStart(made)
        stream = made
    }
}

struct TrashIcon: View {
    @ObservedObject private var state = TrashState.shared
    @ObservedObject private var settings = AppSettings.shared
    /// macOS may draw the bin in another way after a change of the look of its icons.
    @ObservedObject private var watch = IconWatch.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let level = state.level, shows = settings.values.myDock.showsTrashLevel
        ZStack {
            Image(nsImage: shows ? TrashPicture.image(level) : TrashPicture.plain(full: level != .empty))
                .resizable().interpolation(.high)
                .id("\(level) \(shows) \(watch.turn)")
                .transition(.opacity)
        }
        .animation(settings.values.calm || reduceMotion ? nil : .easeInOut(duration: 0.4), value: level)
        .onAppear { state.refresh() }
    }
}

/// The bin of macOS itself, filled a little or a lot: what is in it shines dull through its wall, and the paper macOS
/// puts in a full bin sticks out. Drawn once for each level, with the pictures of this Mac.
enum TrashPicture {
    private static var made: [TrashLevel: NSImage] = [:]
    private static let side = 512
    /// Which mix lies in the bin: another one after it was emptied.
    private(set) static var mix = UInt64.random(in: 1...UInt64(UInt32.max))

    static func newMix(_ seed: UInt64 = .random(in: 1...UInt64(UInt32.max))) {
        mix = seed
        made = [:]
    }

    /// Draws the same mix again, with the bin as macOS shows it now.
    static func forget() { made = [:] }

    static func plain(full: Bool) -> NSImage { NSImage(named: full ? NSImage.trashFullName : NSImage.trashEmptyName) ?? NSImage() }

    /// The bin has this shape since macOS 26. An older one shows only empty or full, as macOS itself does.
    static func image(_ level: TrashLevel) -> NSImage {
        guard #available(macOS 26, *), level != .empty else { return plain(full: level != .empty) }
        if let image = made[level] { return image }
        let image = draw(level) ?? plain(full: true)
        made[level] = image
        return image
    }

    private static func draw(_ level: TrashLevel) -> NSImage? {
        guard let empty = bitmap(side, { plain(full: false).draw(in: $0) }), let full = bitmap(side, { plain(full: true).draw(in: $0) }),
              let bin = empty.cgImage, let paper = paper(empty, full), let inside = contents(level),
              let map = bitmap(side, { _ in
                  guard let cg = NSGraphicsContext.current?.cgContext else { return }
                  // From here everything counts from 0 to 1, from the bottom left.
                  cg.scaleBy(x: Double(side), y: Double(side))
                  cg.interpolationQuality = .high
                  let all = CGRect(x: 0, y: 0, width: 1, height: 1)
                  cg.draw(bin, in: all)
                  cg.saveGState()
                  cg.addPath(wall)
                  cg.clip()
                  cg.draw(inside, in: all)
                  // The wall itself, over what is in it.
                  cg.setAlpha(0.42)
                  cg.draw(bin, in: all)
                  cg.restoreGState()
                  guard level == .nearly || level == .heaped else { return }
                  cg.addPath(aboveFrontEdge)
                  cg.clip()
                  if level == .heaped {
                      var rubbish = Rubbish(seed: mix &+ 7)
                      for piece in rubbish.heap() { rubbish.draw(piece, in: cg) }
                      cg.draw(paper, in: all)
                  } else {
                      cg.draw(paper, in: all.offsetBy(dx: 0, dy: -0.045))
                  }
              }) else { return nil }
        let image = NSImage(size: NSSize(width: side, height: side))
        image.addRepresentation(map)
        return image
    }

    private static func bitmap(_ side: Int, _ draw: (NSRect) -> Void) -> NSBitmapImageRep? {
        guard let map = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: map) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        draw(NSRect(x: 0, y: 0, width: side, height: side))
        return map
    }

    /// Only the paper that sticks out of a full bin: where the full picture differs from the empty one, above the front edge.
    private static func paper(_ empty: NSBitmapImageRep, _ full: NSBitmapImageRep) -> CGImage? {
        guard let out = bitmap(side, { full.draw(in: $0) }), let from = empty.bitmapData, let to = out.bitmapData,
              empty.bytesPerRow == out.bytesPerRow else { return nil }
        let row = out.bytesPerRow, high = side / 4
        for x in 0..<side {
            var part = (0..<high).map { y -> Double in
                let at = y * row + x * 4
                let differs = (0..<4).map { abs(Int(from[at + $0]) - Int(to[at + $0])) }.max() ?? 0
                return min(1, max(0, Double(differs - 40) / 30))
            }
            // Grey paper in front of the grey back edge hardly differs: a small gap between paper and paper is paper too.
            var last: Int?
            for y in 0..<high where part[y] > 0.5 {
                if let from = last, y - from > 1, y - from <= 22 { for gap in (from + 1)..<y { part[gap] = 1 } }
                last = y
            }
            for y in 0..<side {
                for n in 0..<4 { to[y * row + x * 4 + n] = y < high ? UInt8(Double(to[y * row + x * 4 + n]) * part[y]) : 0 }
            }
        }
        return out.cgImage
    }

    /// What is in it, as seen through dull plastic: blurred, but you still see that it is all kinds of things.
    private static func contents(_ level: TrashLevel) -> CGImage? {
        let sharp = bitmap(side) { all in
            guard let cg = NSGraphicsContext.current?.cgContext else { return }
            cg.scaleBy(x: all.width, y: all.height)
            var rubbish = Rubbish(seed: mix)
            let pieces = rubbish.pile(top: [0, 0.24, 0.45, 0.72, 0.8][level.rawValue])
            for piece in pieces.reversed() { rubbish.draw(piece, in: cg) }
        }
        guard let made = sharp?.cgImage, let blur = CIFilter(name: "CIGaussianBlur") else { return nil }
        let image = CIImage(cgImage: made)
        blur.setValue(image, forKey: kCIInputImageKey)
        blur.setValue(8, forKey: kCIInputRadiusKey)
        return blur.outputImage.flatMap { CIContext().createCGImage($0, from: image.extent) }
    }

    // MARK: Shapes, measured on the bin of macOS

    private static func shape(_ make: (CGMutablePath) -> Void) -> CGPath {
        let path = CGMutablePath()
        make(path)
        path.closeSubpath()
        var turned = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 1)
        return path.copy(using: &turned) ?? path
    }

    private static var wall: CGPath {
        shape { path in
            path.move(to: CGPoint(x: 0.146, y: 0.212))
            path.addCurve(to: CGPoint(x: 0.854, y: 0.212), control1: CGPoint(x: 0.21, y: 0.249), control2: CGPoint(x: 0.79, y: 0.249))
            path.addLine(to: CGPoint(x: 0.778, y: 0.82))
            path.addQuadCurve(to: CGPoint(x: 0.68, y: 0.896), control: CGPoint(x: 0.765, y: 0.896))
            path.addLine(to: CGPoint(x: 0.32, y: 0.896))
            path.addQuadCurve(to: CGPoint(x: 0.222, y: 0.82), control: CGPoint(x: 0.235, y: 0.896))
        }
    }

    private static var aboveFrontEdge: CGPath {
        shape { path in
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: 1, y: 0))
            path.addLine(to: CGPoint(x: 0.85, y: 0.176))
            path.addCurve(to: CGPoint(x: 0.7, y: 0.223), control1: CGPoint(x: 0.85, y: 0.21), control2: CGPoint(x: 0.78, y: 0.223))
            path.addLine(to: CGPoint(x: 0.3, y: 0.223))
            path.addCurve(to: CGPoint(x: 0.15, y: 0.176), control1: CGPoint(x: 0.22, y: 0.223), control2: CGPoint(x: 0.15, y: 0.21))
        }
    }
}
