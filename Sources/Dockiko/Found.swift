import SwiftUI

// A setting found with "Search the settings" lights up for a moment, so you see where it is.

final class Found: ObservableObject {
    static let shared = Found()
    /// The titles of what lights up now.
    @Published var titles: Set<String> = []
    private var turn = 0
    #if DEBUG
    /// The settings that were on the screen while they had to light up, for the stress test.
    var seen: Set<String> = []
    #endif
    /// What is on the page now, counted: a setting that is only there with another choice lets its part light up.
    private var present: [String: Int] = [:]

    func appear(_ title: String) { present[title, default: 0] += 1 }
    func disappear(_ title: String) { present[title, default: 1] -= 1 }

    /// Lights up a setting, or the part it belongs to when it is not there now. Gives the one that lights up.
    func light(_ title: String, else near: String?) -> String {
        turn += 1
        let now = turn
        let shown = present[title, default: 0] > 0 ? title : near ?? title
        titles = [shown]
        #if DEBUG
        if present[shown, default: 0] > 0 { seen.insert(shown) }
        #endif
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { if now == self.turn { self.titles = [] } }
        return shown
    }
}

/// On every row and card with a title: the place to scroll to, and its light.
struct FoundMark: ViewModifier {
    let title: String?
    var corner = 8.0
    @ObservedObject private var found = Found.shared

    func body(content: Content) -> some View {
        if let title {
            let on = found.titles.contains(title)
            content
                .background(RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Color.accent.opacity(on ? 0.3 : 0)).padding(corner > 8 ? 0 : -5)
                    .animation(.easeInOut(duration: 0.35), value: on))
                .id(title)
                .onAppear { found.appear(title) }
                .onDisappear { found.disappear(title) }
        } else { content }
    }
}
