import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// A mark of your own under open apps: a picture or a GIF you choose. Dockiko never uses the file itself: it cuts off the
/// empty edge, makes it small and keeps only that, as one (moving) PNG between its settings.
final class OwnMark: ObservableObject {
    static let shared = OwnMark()
    static let maxBytes = 20_000_000
    static let maxFrames = 60
    /// Sharp on every screen, also under the biggest icons.
    static let pixels = 64

    struct Frames { var images: [CGImage]; var times: [Double] }

    @Published private(set) var frames: Frames?
    let file: URL
    var exists: Bool { frames != nil }

    init(file: URL = AppInfo.home.appendingPathComponent("Own mark.png")) {
        self.file = file
        frames = Self.read(file)
    }

    /// Reads a picture or a moving one, small and without its empty edge. Nil when it is no picture, or too big a file.
    static func read(_ url: URL) -> Frames? {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])).flatMap { $0.isRegularFile == true ? $0.fileSize : nil } ?? 0
        guard size > 0, size <= maxBytes, let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return nil }
        // A long GIF keeps its whole story with fewer pictures: every second, third … one, shown that much longer.
        let step = max(1, Int((Double(count) / Double(maxFrames)).rounded(.up)))
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: pixels * 4]
        var images: [CGImage] = [], times: [Double] = []
        for index in 0..<count {
            let time = delay(source, index)
            if index % step != 0 { if !times.isEmpty { times[times.count - 1] += time }; continue }
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else { continue }
            images.append(image)
            times.append(time)
        }
        guard let fitted = fit(images), !fitted.isEmpty else { return nil }
        return Frames(images: fitted, times: times)
    }

    private static func delay(_ source: CGImageSource, _ index: Int) -> Double {
        let all = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        for (kind, exact, plain) in [(kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFDelayTime),
                                     (kCGImagePropertyPNGDictionary, kCGImagePropertyAPNGUnclampedDelayTime, kCGImagePropertyAPNGDelayTime)] {
            guard let part = all?[kind] as? [CFString: Any] else { continue }
            let time = [part[exact], part[plain]].compactMap { ($0 as? NSNumber)?.doubleValue }.first { $0 > 0 } ?? 0
            // As browsers do: a GIF without a real time plays at ten pictures a second.
            return time.isFinite && time >= 0.02 ? min(time, 10) : 0.1
        }
        return 0.1
    }

    /// All pictures in one square, cut to the part that is not see-through in any of them, so a moving mark does not jump.
    private static func fit(_ images: [CGImage]) -> [CGImage]? {
        guard let first = images.first, first.width > 0, first.height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let side = pixels * 2, info = CGImageAlphaInfo.premultipliedLast.rawValue
        func draw(_ image: CGImage, _ side: Int, _ rect: CGRect) -> CGContext? {
            let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space, bitmapInfo: info)
            context?.interpolationQuality = .high
            context?.draw(image, in: rect)
            return context
        }
        let scale = Double(side) / Double(max(first.width, first.height))
        let whole = CGRect(x: 0, y: 0, width: Double(first.width) * scale, height: Double(first.height) * scale)
        var (minX, minY, maxX, maxY) = (side, side, -1, -1)
        for image in images {
            guard let context = draw(image, side, whole), let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
            // The points belong to the context: it has to stay until they are read.
            withExtendedLifetime(context) {
                for y in 0..<side { for x in 0..<side where data[(y * side + x) * 4 + 3] > 12 {
                    (minX, maxX, minY, maxY) = (min(minX, x), max(maxX, x), min(minY, y), max(maxY, y))
                } }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        // Rows count from the top, drawing from the bottom.
        let box = CGRect(x: minX, y: side - 1 - maxY, width: maxX - minX + 1, height: maxY - minY + 1)
        let zoom = Double(pixels) / max(box.width, box.height)
        let place = CGRect(x: (Double(pixels) - box.width * zoom) / 2 - box.minX * zoom, y: (Double(pixels) - box.height * zoom) / 2 - box.minY * zoom,
                           width: whole.width * zoom, height: whole.height * zoom)
        return images.compactMap { draw($0, pixels, place)?.makeImage() }
    }

    /// Takes over a picture; false when it cannot be used, and then the one before stays.
    @discardableResult func take(_ url: URL) -> Bool {
        guard let new = Self.read(url) else { return false }
        let data = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, new.images.count, nil) else { return false }
        if new.images.count > 1 {
            CGImageDestinationSetProperties(target, [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGLoopCount: 0]] as CFDictionary)
        }
        for (image, time) in zip(new.images, new.times) {
            CGImageDestinationAddImage(target, image, [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: time]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(target) else { return false }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
        } catch { return false }
        frames = new
        return true
    }

    /// Asks for a picture or a GIF, and shows it under the open apps at once.
    static func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.gif, .png, .jpeg, .heic, .tiff, .webP]
        panel.allowsMultipleSelection = false
        panel.prompt = L("Choose")
        panel.message = L("Choose a small picture or a GIF. One with a see-through background looks best.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if shared.take(url) { AppSettings.shared.change { $0.myDock.dots = .own } }
        else { ViewState.shared.message = L("This picture cannot be used as a mark. Try another one, such as a PNG or a GIF.") }
    }
}

/// Shows the own mark. Core Animation plays a moving one outside the app, so it costs Dockiko no work.
struct OwnMarkView: NSViewRepresentable {
    let frames: OwnMark.Frames
    let moves: Bool

    final class Picture: NSView {
        var shown: CGImage?
        var moves: Bool?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    func makeNSView(context: Context) -> Picture {
        let view = Picture()
        view.wantsLayer = true
        view.layer?.contentsGravity = .resizeAspect
        view.layer?.minificationFilter = .trilinear
        return view
    }

    func updateNSView(_ view: Picture, context: Context) {
        guard let layer = view.layer, let first = frames.images.first, view.shown !== first || view.moves != moves else { return }
        (view.shown, view.moves) = (first, moves)
        layer.contents = first
        layer.removeAnimation(forKey: "play")
        guard moves, frames.images.count > 1 else { return }
        let whole = frames.times.reduce(0, +)
        var at = 0.0
        let play = CAKeyframeAnimation(keyPath: "contents")
        play.values = frames.images
        play.keyTimes = frames.times.map { time in defer { at += time }; return NSNumber(value: at / whole) } + [1]
        play.calculationMode = .discrete
        play.duration = whole
        play.repeatCount = .infinity
        play.isRemovedOnCompletion = false
        layer.add(play, forKey: "play")
    }
}
