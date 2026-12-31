#if DEBUG
import AppKit
import SwiftUI

/// `Dockiko --smooth-test` (debug builds only, with DOCKIKO_HOME): how long the main thread is busy for one picture
/// while someone drags a slider, scrolls, changes page or moves over My Dock. Above 16 ms a picture is dropped at 60 Hz.
enum SmoothTest {
    private static var woke = CFAbsoluteTimeGetCurrent()
    private static var busy: [Double] = []
    /// The same in computing time of the main thread: other programs that keep the Mac busy do not count in it.
    private static var computed: [Double] = []
    private static var computedAtWake = 0.0
    private static var computing: Double { Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1_000_000 }

    private static func watch() {
        let wake = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.afterWaiting.rawValue, true, -1_000_000) { _, _ in (woke, computedAtWake) = (CFAbsoluteTimeGetCurrent(), computing) }
        // After SwiftUI and Core Animation, which draw just before the loop sleeps.
        let sleep = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 10_000_000) { _, _ in
            busy.append((CFAbsoluteTimeGetCurrent() - woke) * 1000)
            computed.append(computing - computedAtWake)
            (woke, computedAtWake) = (CFAbsoluteTimeGetCurrent(), computing)
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), wake, .commonModes)
        CFRunLoopAddObserver(CFRunLoopGetMain(), sleep, .commonModes)
    }

    private static func scrollView(in view: NSView?) -> NSScrollView? {
        guard let view else { return nil }
        if let scroll = view as? NSScrollView, (scroll.documentView?.frame.height ?? 0) > scroll.frame.height + 50 { return scroll }
        for sub in view.subviews { if let found = scrollView(in: sub) { return found } }
        return nil
    }

    static func run() {
        guard AppInfo.isTest else { print("smooth test needs DOCKIKO_HOME"); exit(2) }
        setvbuf(stdout, nil, _IOLBF, 0)
        let settings = AppSettings.shared, state = ViewState.shared
        // Not the welcome: that is another, shorter page.
        settings.change { $0.knowsBasics = true }
        MyDock.shared.turnOn()
        MyDock.shared.hoverScreen = MyDock.shared.screensInUse.first.map { MyDock.panelKey($0, index: 0) } ?? ""
        func scroll(_ n: Int) {
            guard let view = scrollView(in: NSApp.windows.first { $0.title == "Dockiko" }?.contentView), let page = view.documentView else { return }
            let room = page.frame.height - view.contentView.bounds.height
            view.contentView.scroll(to: NSPoint(x: 0, y: min(room, Double(n) * 25)))
            view.reflectScrolledClipView(view.contentView)
        }
        // name, page, steps, seconds between steps, what one step does
        let all: [(String, AppTab, Int, Double, (Int) -> Void)] = [
            ("nothing", .myDock, 60, 0.016, { _ in }),
            ("size slider, page My Dock", .myDock, 120, 0.016, { n in settings.change { $0.myDock.iconSize = 40 + Double(n % 40) / 2 } }),
            ("see-through slider, page My Dock", .myDock, 120, 0.016, { n in settings.change { $0.myDock.opacity = 0.5 + Double(n % 50) / 100 } }),
            ("scrolling, page My Dock", .myDock, 120, 0.016, scroll),
            ("mouse over My Dock, its page open", .myDock, 40, 0.1, { n in let t = MyDock.shared.tiles; if !t.isEmpty { MyDock.shared.hovered = t[n % t.count].id } }),
            ("mouse over My Dock, page Search", .search, 40, 0.1, { n in let t = MyDock.shared.tiles; if !t.isEmpty { MyDock.shared.hovered = t[n % t.count].id } }),
            ("dragging an icon on My Dock", .search, 160, 0.016, { n in
                let dock = MyDock.shared
                guard n < 159, let room = dock.room(of: dock.hoverScreen ?? "") else { return dock.endDrag() }
                let ruler = DockRuler(dock.options, size: dock.size), (spots, length) = ruler.spots(dock.tiles), start = room.width / 2 - length / 2 + (spots.first?.lowerBound ?? 0) + 10
                let from = CGPoint(x: start, y: room.height - 4 - ruler.iconAcross)
                dock.drag(from: from, to: CGPoint(x: start + length * abs(sin(Double(n) / 25)), y: from.y - 10), screen: dock.hoverScreen ?? "")
                if n == 80, dock.carried == nil { print("dragging: NOTHING was picked up") }
            }),
            ("size slider, page Real Dock", .realDock, 120, 0.016, { n in RealDock.shared.draft.size = 40 + Double(n % 40) }),
            ("to Real Dock and back to Settings", .settings, 12, 0.2, { n in state.tab = n % 2 == 0 ? .realDock : .settings }),
            ("to My Dock and back to Settings", .settings, 12, 0.2, { n in state.tab = n % 2 == 0 ? .myDock : .settings }),
            ("to Search and back to Settings", .settings, 12, 0.2, { n in state.tab = n % 2 == 0 ? .search : .settings }),
            ("between the parts of My Dock", .myDock, 16, 0.2, { n in state.section = AppTab.myDock.sections[n % 6] }),
            ("size slider, part Icons", .myDock, 120, 0.016, { n in state.section = .icons; settings.change(\Preferences.myDock.iconSize) { $0.myDock.iconSize = 40 + Double(n % 40) / 2 } }),
            ("round corners slider, part Bar", .myDock, 120, 0.016, { n in state.section = .bar; settings.change(\Preferences.myDock.roundness) { $0.myDock.roundness = Double(n % 50) / 50 } }),
            ("a choice under the mouse", .myDock, 40, 0.1, { n in let e = HoverEffect.allCases[n / 10 % 5]; state.section = .movement
                Trying.shared.enter(.init(id: "mouse \(e.rawValue)", text: e.title, show: .mouse) { $0.underMouse = e }) }),
            ("choosing a look", .myDock, 16, 0.2, { n in DockLook.builtIn[n % 8].use() }),
            ("a change on the page Settings", .settings, 60, 0.05, { _ in settings.change { $0.autoProfiles.toggle() } }),
            ("search bar open and close", .settings, 12, 0.5, { n in n % 2 == 0 ? Search.shared.show() : Search.shared.hide() }),
            ("typing in the search bar", .settings, 40, 0.12, { n in Search.shared.show(); Search.shared.query = String("safari".prefix(n % 6 + 1)) }),
        ]
        // DOCKIKO_PART=search: only the parts with that word in their name.
        let only = ProcessInfo.processInfo.environment["DOCKIKO_PART"], parts = all.filter { only == nil || $0.0.contains(only!) }
        watch()
        func part(_ index: Int) {
            guard index < parts.count else {
                if only != nil { exit(0) }
                return typeNumbers()
            }
            let (name, tab, steps, wait, body) = parts[index]
            MyDock.shared.hovered = nil
            Trying.shared.leave(Trying.shared.offer?.id ?? "")
            state.tab = tab
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                if let page = scrollView(in: NSApp.windows.first { $0.title == "Dockiko" }?.contentView), index == 1 || index == 6 { print("page \(tab) is \(Int(page.documentView?.frame.height ?? 0)) points high, the window shows \(Int(page.frame.height))") }
                (busy, computed) = ([], [])
                let start = CFAbsoluteTimeGetCurrent()
                func step(_ n: Int) {
                    guard n < steps else {
                        let took = CFAbsoluteTimeGetCurrent() - start, sorted = busy.sorted()
                        func at(_ part: Double) -> Double { sorted.isEmpty ? 0 : sorted[min(sorted.count - 1, Int(Double(sorted.count) * part))] }
                        print("\(name.padding(toLength: 36, withPad: " ", startingAt: 0)) busy \(String(format: "%3.0f%%  p50 %5.1f  p95 %5.1f  max %5.1f ms  over 16 ms: %d of %d", busy.reduce(0, +) / took / 10, at(0.5), at(0.95), sorted.last ?? 0, busy.filter { $0 > 16 }.count, busy.count))  computed \(String(format: "%.0f ms, max %.1f", computed.reduce(0, +), computed.max() ?? 0))")
                        return part(index + 1)
                    }
                    body(n)
                    DispatchQueue.main.asyncAfter(deadline: .now() + wait) { step(n + 1) }
                }
                step(0)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { part(0) }
    }

    /// Types in the first number of My Dock › Icons (the size of the icons), in the real window, without keys or mouse.
    private static func typeNumbers() {
        let settings = AppSettings.shared, state = ViewState.shared
        state.show(.myDock, .icons)
        settings.change { $0.myDock.iconSize = 48 }
        func fields(_ view: NSView?) -> [NSTextField] { view.map { ($0 as? NSTextField).map { [$0] } ?? $0.subviews.flatMap { fields($0) } } ?? [] }
        let tries: [(String, Double)] = [("60", 60), ("5000", 96), ("abc", 96), ("41,4", 41)]
        func next(_ n: Int) {
            guard n < tries.count else { exit(0) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                guard let window = NSApp.windows.first(where: { $0.title == "Dockiko" }),
                      let field = fields(window.contentView).first(where: { $0.isEditable && $0.stringValue == "\(Int(settings.values.myDock.iconSize))" }) else { print("typing: no field found"); exit(1) }
                window.makeFirstResponder(field)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    (window.firstResponder as? NSTextView)?.insertText(tries[n].0, replacementRange: NSRange(location: 0, length: field.stringValue.count))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        // The odd ones leave the field, the others press Return.
                        if n % 2 == 1 { window.makeFirstResponder(nil) } else { (window.firstResponder as? NSTextView)?.insertNewline(nil) }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            let now = settings.values.myDock.iconSize
                            print("typing \(tries[n].0): \(now), field shows \(field.stringValue): \(now == tries[n].1 && field.stringValue == "\(Int(tries[n].1))" ? "ok" : "WRONG")")
                            window.makeFirstResponder(nil)
                            next(n + 1)
                        }
                    }
                }
            }
        }
        next(0)
    }
}
#endif
