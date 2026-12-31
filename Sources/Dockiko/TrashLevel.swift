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
        if found != count { count = found }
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

    var body: some View {
        let level = state.level, shows = settings.values.myDock.showsTrashLevel
        ZStack {
            Image(nsImage: shows ? TrashPicture.image(level) : TrashPicture.plain(full: level != .empty))
                .resizable().interpolation(.high)
                .id("\(level) \(shows)")
                .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.4), value: level)
        .onAppear { state.refresh() }
    }
}

/// The bin of macOS itself, filled a little or a lot: what is in it shines dull through its wall, and the paper macOS
/// puts in a full bin sticks out. Drawn once for each level, with the pictures of this Mac.
enum TrashPicture {
    private static var made: [TrashLevel: NSImage] = [:]
    private static let side = 512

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
              let bin = empty.cgImage, let paper = paper(empty, full), let inside = contents(level, paper),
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
                  cg.setAlpha(0.5)
                  cg.draw(bin, in: all)
                  cg.restoreGState()
                  guard level == .nearly || level == .heaped else { return }
                  cg.addPath(aboveFrontEdge)
                  cg.clip()
                  if level == .heaped {
                      // A second layer behind it, the other way round.
                      cg.saveGState()
                      cg.translateBy(x: 0.92, y: 0.2)
                      cg.scaleBy(x: -0.84, y: 0.84)
                      cg.draw(paper, in: all)
                      cg.restoreGState()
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

    /// What is in it, as seen through dull plastic: the same paper in rows from the bottom up, blurred.
    private static func contents(_ level: TrashLevel, _ paper: CGImage) -> CGImage? {
        let rows = [0, 2, 4, 6, 6][level.rawValue]
        let sharp = bitmap(side) { all in
            guard let cg = NSGraphicsContext.current?.cgContext else { return }
            for row in (0..<rows).reversed() {
                // The paper is at 0.15 to 0.85 of its picture, 0.78 to 0.93 high. Every row starts somewhere else, and every
                // other one is the other way round, so nobody sees that it is the same paper.
                let turned = row % 2 == 1, start = [0.0, 0.3, 0.5, 0.15, 0.42, 0.62][row]
                for x in [start, start - 0.66] {
                    cg.saveGState()
                    cg.scaleBy(x: all.width, y: all.height)
                    cg.translateBy(x: turned ? x + 1 : x, y: Double(row) * 0.108 - 0.69)
                    cg.scaleBy(x: turned ? -1 : 1, y: 1)
                    cg.draw(paper, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                    cg.restoreGState()
                }
            }
        }
        guard let made = sharp?.cgImage, let blur = CIFilter(name: "CIGaussianBlur") else { return nil }
        let image = CIImage(cgImage: made).applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.7])
        blur.setValue(image, forKey: kCIInputImageKey)
        blur.setValue(9, forKey: kCIInputRadiusKey)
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
