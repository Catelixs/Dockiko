import AppKit
import SwiftUI

// The glass of macOS 26 and later (NSGlassEffectView, a public part of macOS): light bends at its edge and what is
// behind it shines through. Older versions of macOS get the soft blur Dockiko always had.

/// What the theme Glass is made of.
enum DockGlass: String, Codable, CaseIterable, Identifiable {
    /// How Glass was before 0.2.0; settings and files without this value keep it.
    case blur, real, clear
    var id: String { rawValue }
    var title: String {
        switch self {
        case .blur: return L("Soft blur")
        case .real: return L("Glass of macOS")
        case .clear: return L("Clear glass of macOS")
        }
    }

    /// This macOS has the real glass.
    static var isPossible: Bool { if #available(macOS 26, *) { return true } else { return false } }

    /// What this Mac shows: the blur when there is no real glass.
    var shown: DockGlass { Self.isPossible ? self : .blur }
}

@available(macOS 26, *)
struct RealGlass: NSViewRepresentable {
    let clear: Bool
    let corner: Double

    func makeNSView(context: Context) -> NSGlassEffectView { NSGlassEffectView() }

    func updateNSView(_ view: NSGlassEffectView, context: Context) {
        let style: NSGlassEffectView.Style = clear ? .clear : .regular
        if view.style != style { view.style = style }
        if view.cornerRadius != corner { view.cornerRadius = corner }
    }
}

extension MyDockSettings {
    /// My Dock is made of the glass of macOS now.
    var hasRealGlass: Bool { theme == .glass && glass.shown != .blur }
}
