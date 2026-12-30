import AppKit
import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

// "Find match", like in Widiko and Velieko: colours for My Dock and the search bar, taken from the wallpaper.
// Every click shows another idea. Everything is measured on this Mac.

/// What the wallpaper looks like: its average colour, its strongest hues, and how light the bottom is (where a Dock sits).
struct WallpaperPalette: Equatable {
    var average = NSColor(calibratedRed: 0.35, green: 0.3, blue: 0.45, alpha: 1)
    /// Hues from 0 to 1, the strongest first. Empty for a grey wallpaper.
    var hues: [Double] = []
    /// 0 is black, 1 is white, by what the eye sees.
    var bottomLight = 0.4
    var light = 0.4

    /// Several pictures (moments of a video) together.
    static func measure(_ images: [CGImage]) -> WallpaperPalette? {
        let all = images.compactMap { measure($0) }
        guard let first = all.first else { return nil }
        guard all.count > 1 else { return first }
        let count = Double(all.count)
        let colours = all.map { $0.average.usingColorSpace(.sRGB) ?? $0.average }
        var hues: [Double] = []
        for found in all.flatMap(\.hues) where !hues.contains(where: { abs($0 - found) < 0.04 || abs($0 - found) > 0.96 }) { hues.append(found) }
        return WallpaperPalette(average: NSColor(srgbRed: colours.map(\.redComponent).reduce(0, +) / count, green: colours.map(\.greenComponent).reduce(0, +) / count,
                                                 blue: colours.map(\.blueComponent).reduce(0, +) / count, alpha: 1),
                                hues: Array(hues.prefix(6)), bottomLight: all.map(\.bottomLight).reduce(0, +) / count, light: all.map(\.light).reduce(0, +) / count)
    }

    /// The picture in a few large dots.
    static func measure(_ image: CGImage) -> WallpaperPalette? {
        let wide = 48, high = 30
        guard let context = CGContext(data: nil, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: wide, height: high))
        guard let data = context.data?.bindMemory(to: UInt8.self, capacity: wide * high * 4) else { return nil }
        var colours: [NSColor] = [], red = 0.0, green = 0.0, blue = 0.0, bottom = 0.0, all = 0.0, bottomCount = 0.0
        for row in 0..<high {
            for column in 0..<wide {
                let i = (row * wide + column) * 4
                let (r, g, b) = (Double(data[i]) / 255, Double(data[i + 1]) / 255, Double(data[i + 2]) / 255)
                let colour = NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
                colours.append(colour)
                (red, green, blue) = (red + r, green + g, blue + b)
                let seen = 0.299 * r + 0.587 * g + 0.114 * b
                all += seen
                // The first row in memory is the highest: the lowest fifth is where the Dock is.
                if row >= high * 4 / 5 { bottom += seen; bottomCount += 1 }
            }
        }
        let count = Double(wide * high)
        return WallpaperPalette(average: NSColor(srgbRed: red / count, green: green / count, blue: blue / count, alpha: 1),
                                hues: hues(colours), bottomLight: bottom / max(bottomCount, 1), light: all / count)
    }

    /// The same way as Widiko: twelve groups of hues, weighed by how colourful they are.
    static func hues(_ colours: [NSColor]) -> [Double] {
        var weights = [Double](repeating: 0, count: 12), turns = [(x: Double, y: Double)](repeating: (0, 0), count: 12)
        for colour in colours {
            let spread = colour.saturationComponent * colour.brightnessComponent
            guard spread > 0.12 else { continue }
            let hue = colour.hueComponent, group = min(11, Int(hue * 12)), weight = spread * spread
            weights[group] += weight
            turns[group].x += cos(hue * 2 * .pi) * weight
            turns[group].y += sin(hue * 2 * .pi) * weight
        }
        return weights.indices.filter { weights[$0] > Double(colours.count) * 0.002 }.sorted { weights[$0] > weights[$1] }.map {
            let turn = atan2(turns[$0].y, turns[$0].x) / (2 * .pi)
            return turn < 0 ? turn + 1 : turn
        }
    }
}

/// A look found for the wallpaper: two colours from top to bottom, and whether the bar is dark (then its text is white).
struct MatchedLook: Codable, Equatable {
    var top: UInt32
    var bottom: UInt32
    var dark: Bool
    /// Which idea this was; following the wallpaper keeps the same kind of idea.
    var turn = 0

    init(top: UInt32, bottom: UInt32, dark: Bool, turn: Int = 0) { (self.top, self.bottom, self.dark, self.turn) = (top, bottom, dark, turn) }

    /// Two colours you chose yourself; dark when they are dark together, so the text on it stays readable.
    static func own(top: UInt32, bottom: UInt32) -> MatchedLook {
        func light(_ hex: UInt32) -> Double {
            0.299 * Double(hex >> 16 & 0xFF) / 255 + 0.587 * Double(hex >> 8 & 0xFF) / 255 + 0.114 * Double(hex & 0xFF) / 255
        }
        return MatchedLook(top: top & 0xFFFFFF, bottom: bottom & 0xFFFFFF, dark: (light(top) + light(bottom)) / 2 < 0.58)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        top = c.value(.top, 0xFFC83D) & 0xFFFFFF
        bottom = c.value(.bottom, 0xFF6A3D) & 0xFFFFFF
        dark = c.value(.dark, false)
        turn = min(max(c.value(.turn, 0), 0), 10_000)
    }

    /// Idea number `turn` for this wallpaper. The first is in the mood of the wallpaper; next ones try other hues and moods.
    static func idea(_ palette: WallpaperPalette, turn: Int) -> MatchedLook {
        let hues = palette.hues
        let kinds = 3, kind = (turn / max(hues.count, 1)) % kinds
        // Light wallpaper at the bottom: a light bar fits in; a dark one: a deep bar.
        let moodDark = palette.bottomLight < 0.5
        func hex(_ hue: Double, _ saturation: Double, _ brightness: Double) -> UInt32 {
            let colour = NSColor(calibratedHue: (hue.truncatingRemainder(dividingBy: 1) + 1).truncatingRemainder(dividingBy: 1), saturation: min(max(saturation, 0), 1),
                                 brightness: min(max(brightness, 0), 1), alpha: 1).usingColorSpace(.sRGB) ?? .gray
            return UInt32(colour.redComponent * 255) << 16 | UInt32(colour.greenComponent * 255) << 8 | UInt32(colour.blueComponent * 255)
        }
        guard !hues.isEmpty else {
            // A grey wallpaper: calm greys, light or dark, with a touch of its own colour.
            let base = palette.average.usingColorSpace(.sRGB) ?? .gray
            let hue = base.hueComponent, dark = turn % 2 == 0 ? moodDark : !moodDark
            return dark ? MatchedLook(top: hex(hue, 0.12, 0.34), bottom: hex(hue, 0.15, 0.2), dark: true, turn: turn)
                        : MatchedLook(top: hex(hue, 0.05, 0.98), bottom: hex(hue, 0.08, 0.88), dark: false, turn: turn)
        }
        let main = hues[turn % hues.count]
        let second = hues.count > 1 ? hues[(turn + 1) % hues.count] : main + 0.07
        // Not too far apart on the colour wheel, so the gradient stays soft.
        var distance = second - main
        if distance > 0.5 { distance -= 1 } else if distance < -0.5 { distance += 1 }
        let other = main + max(-0.12, min(0.12, distance))
        switch kind {
        case 0 where moodDark, 2 where !moodDark:
            return MatchedLook(top: hex(main, 0.55, 0.42), bottom: hex(other, 0.62, 0.24), dark: true, turn: turn)
        case 1:
            // Bright and colourful, like the Sun theme: white text reads well on it.
            return MatchedLook(top: hex(main, 0.62, 0.92), bottom: hex(other, 0.78, 0.7), dark: true, turn: turn)
        default:
            return MatchedLook(top: hex(main, 0.16, 0.99), bottom: hex(other, 0.3, 0.9), dark: false, turn: turn)
        }
    }
}

extension MyDock {
    /// The next idea for the wallpaper; the theme becomes Match.
    func findMatch() {
        // First look whether the wallpaper changed: Velieko may show another video now.
        WallpaperColour.shared.refresh {
            let palette = WallpaperColour.shared.palette
            let now = self.options.theme == .match ? (self.options.match?.turn ?? -1) + 1 : 0
            let look = MatchedLook.idea(palette, turn: now)
            AppSettings.shared.change { $0.myDock.match = look; $0.myDock.theme = .match }
        }
    }

    /// The wallpaper changed: the colours follow with the same kind of idea, when that is wanted.
    func followWallpaper(_ palette: WallpaperPalette) {
        guard options.theme == .match, options.followsWallpaper, let old = options.match else { return }
        let look = MatchedLook.idea(palette, turn: old.turn)
        if look != old { AppSettings.shared.changeQuietly { $0.myDock.match = look } }
    }
}

// MARK: - Velieko

/// What Dockiko reads from Velieko's settings, the same way as Widiko does. It never writes there.
/// Velieko draws its wallpaper itself, over the one of macOS, so the picture macOS knows can be a different one.
struct Velieko: Decodable {
    static let bundleID = "io.github.catelixs.velieko"

    struct Item: Decodable {
        let id: String, path: String
        let trimStart, trimEnd: Double?
    }

    var mode, selectedVideoID, templateID, target: String?
    var perDisplay: Bool?
    var screenAssignments: [String: String]?
    var playlist: [Item]?

    static var file: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Velieko/settings.json") }
    static var app: NSRunningApplication? { NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first }

    static func read() -> Velieko? { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Velieko.self, from: $0) } }

    /// The file Velieko shows on a screen; nil when it shows nothing there.
    func source(for key: String, resources: URL) -> WallpaperSource? {
        guard target == "desktop" || target == "both" else { return nil }
        var own = perDisplay == true ? screenAssignments?[key] : nil
        if own == "off" { return nil }
        if own == "animated" { own = "template:\(templateID ?? "")" }
        if let given = own, !given.hasPrefix("template:"), playlist?.contains(where: { $0.id == given }) != true { own = nil }
        let choice = own ?? (mode == "video" ? selectedVideoID : nil) ?? "template:\(templateID ?? "")"
        if let item = playlist?.first(where: { $0.id == choice }) {
            let url = URL(fileURLWithPath: item.path)
            let isPhoto = UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true && url.pathExtension.lowercased() != "gif"
            return isPhoto ? .picture(url) : .video(url, item.trimStart ?? 0, item.trimEnd ?? 0)
        }
        switch choice.replacingOccurrences(of: "template:", with: "") {
        case "": return nil
        case "foto-forest": return .picture(resources.appendingPathComponent("FreeImages/photo-forest.jpg"))
        case "mountain-day": return .colours(["#3B5B9A", "#C79FA8", "#F2B989", "#2A2F4A"])
        case "space": return .colours(["#04030F", "#140A34", "#3A1050"])
        case let id: return .video(resources.appendingPathComponent("LiveVideos/\(id).mp4"), 0, 0)
        }
    }
}

enum WallpaperSource: Equatable {
    case picture(URL), video(URL, Double, Double), colours([String])

    /// Where the wallpaper of the main screen comes from now: Velieko when it shows one, otherwise macOS.
    static func now(screen: String, desktop: URL?) -> WallpaperSource? {
        if let app = Velieko.app, let velieko = Velieko.read(),
           let source = velieko.source(for: screen, resources: app.bundleURL?.appendingPathComponent("Contents/Resources") ?? URL(fileURLWithPath: "/")) {
            return source
        }
        return desktop.map { .picture($0) }
    }

    /// Measures it; a video at a few moments. Takes a moment, so not on the main thread.
    func palette() -> WallpaperPalette? {
        switch self {
        case .picture(let url):
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let small = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                             kCGImageSourceThumbnailMaxPixelSize: 160] as CFDictionary) else { return nil }
            return WallpaperPalette.measure([small])
        case .video(let url, let start, let end):
            return WallpaperPalette.measure(Self.frames(url, from: start, to: end))
        case .colours(let list):
            let colours = list.compactMap { hex -> NSColor? in
                guard let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "# ")), radix: 16) else { return nil }
                return NSColor(srgbRed: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255, alpha: 1)
            }
            guard let last = colours.last else { return nil }
            func seen(_ c: NSColor) -> Double { 0.299 * c.redComponent + 0.587 * c.greenComponent + 0.114 * c.blueComponent }
            let count = Double(colours.count)
            let average = NSColor(srgbRed: colours.map(\.redComponent).reduce(0, +) / count, green: colours.map(\.greenComponent).reduce(0, +) / count,
                                  blue: colours.map(\.blueComponent).reduce(0, +) / count, alpha: 1)
            // The colours of a gradient go from top to bottom.
            return WallpaperPalette(average: average, hues: WallpaperPalette.hues(colours), bottomLight: seen(last), light: colours.map(seen).reduce(0, +) / count)
        }
    }

    /// A few pictures spread over the video, as in Widiko.
    static func frames(_ url: URL, from start: Double, to end: Double) -> [CGImage] {
        let asset = AVURLAsset(url: url), ready = DispatchSemaphore(value: 0)
        final class Box: @unchecked Sendable { var seconds = 0.0 }
        let whole = Box()
        Task.detached {
            whole.seconds = (try? await asset.load(.duration)).map(CMTimeGetSeconds) ?? 0
            ready.signal()
        }
        guard ready.wait(timeout: .now() + 10) == .success, whole.seconds.isFinite, whole.seconds > 0.2 else { return [] }
        let last = end > start && end <= whole.seconds ? end : whole.seconds, first = min(max(start, 0), last - 0.1)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 160, height: 160)
        return (0..<5).compactMap { n -> CGImage? in
            try? generator.copyCGImage(at: CMTime(seconds: first + (last - first) * (Double(n) + 0.5) / 5, preferredTimescale: 600), actualTime: nil)
        }
    }

    /// Changes when the file changes, so a new picture under the same name is measured again.
    var key: String {
        func dated(_ url: URL) -> String {
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            return url.path + "#\(date?.timeIntervalSince1970 ?? 0)"
        }
        switch self {
        case .picture(let url): return "p:" + dated(url)
        case .video(let url, let a, let b): return "v:\(a)-\(b):" + dated(url)
        case .colours(let list): return "c:" + list.joined(separator: ",")
        }
    }
}

extension NSScreen {
    /// The same key as Velieko and Widiko use: it stays the same when screens are unplugged or change places.
    var key: String {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else { return "" }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
