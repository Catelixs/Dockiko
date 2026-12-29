#if DEBUG
import AppKit

/// `Dockiko --stress-test` (debug builds only, with DOCKIKO_HOME): does what an impatient person does, very fast,
/// with the real windows, and measures the memory before and after. Never touches the real Dock (a test copy cannot).
enum StressTest {
    static func memory() -> Int {
        var info = mach_task_basic_info(), count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) } }
        return result == KERN_SUCCESS ? Int(info.resident_size) / 1_048_576 : 0
    }

    static func run() {
        guard AppInfo.isTest else { print("stress test needs DOCKIKO_HOME"); exit(2) }
        setvbuf(stdout, nil, _IOLBF, 0)
        let settings = AppSettings.shared
        var steps: [(String, () -> Void)] = []
        func repeatStep(_ name: String, _ times: Int, _ body: @escaping (Int) -> Void) {
            for n in 0..<times { steps.append(("\(name) \(n + 1)/\(times)", { body(n) })) }
        }
        let first = memory()
        repeatStep("My Dock on and off", 50) { n in if n % 2 == 0 { MyDock.shared.turnOn() } else { settings.change { $0.myDock.isOn = false } } }
        repeatStep("hide the real Dock on and off", 50) { n in settings.change { $0.myDock.isOn = true; $0.myDock.hidesRealDock = n % 2 == 0 } }
        repeatStep("theme", 40) { n in settings.change { $0.myDock.theme = [.sun, .glass, .night, .wallpaper][n % 4] } }
        repeatStep("icon size slider", 200) { n in settings.change { $0.myDock.iconSize = 32 + Double(n % 64) } }
        repeatStep("place", 30) { n in settings.change { $0.myDock.edge = DockEdge.allCases[n % 3] } }
        repeatStep("Find match", 30) { _ in MyDock.shared.findMatch() }
        repeatStep("search open and close", 40) { n in n % 2 == 0 ? Search.shared.show() : Search.shared.hide() }
        repeatStep("typing", 60) { n in Search.shared.show(); Search.shared.query = String("saf documents 12*3".prefix(n % 18 + 1)) }
        repeatStep("window open and close", 40) { n in
            if n % 2 == 0 { AppDelegate.shared?.openWindow(tab: AppTab.allCases[n / 2 % 5]) } else { NSApp.windows.first { $0.title == "Dockiko" }?.performClose(nil) }
        }
        repeatStep("hide by itself on and off", 50) { n in settings.change { $0.myDock.isOn = true; $0.myDock.autoHides = n % 2 == 0 } }
        repeatStep("open effects", 100) { n in
            settings.change { $0.myDock.openEffect = OpenEffect.allCases[n % OpenEffect.allCases.count] }
            MyDock.shared.showOpenEffect()
        }
        repeatStep("slide away and back", 60) { n in MyDock.shared.setTucked(n % 2 == 0) }
        repeatStep("remove match and find it again", 20) { n in n % 2 == 0 ? MyDock.shared.removeMatch() : MyDock.shared.findMatch() }
        repeatStep("profiles: make 10, switch 100 times", 110) { n in
            settings.change { prefs in
                if n < Profiles.max { Profiles.add("P\(n)", in: &prefs); prefs.myDock.theme = [.sun, .glass, .night][n % 3] }
                else if let id = prefs.profiles.randomElement()?.id { Profiles.use(id, in: &prefs) }
            }
        }
        repeatStep("language", 20) { n in settings.change { $0.language = n % 2 == 0 ? "nl" : "en" } }
        repeatStep("remove and put back 100 times", 100) { n in
            if n % 2 == 0, let entry = settings.values.myDock.entries.first { MyDock.shared.remove(entry.id) } else { MyDock.shared.undoRemove() }
        }
        repeatStep("apps dropped on a folder 50 times", 50) { n in
            if !settings.values.myDock.entries.contains(where: \.isFolder) { settings.change { $0.myDock.entries.append(.folder("Stress")) } }
            if let folder = settings.values.myDock.entries.first(where: \.isFolder)?.id {
                MyDock.shared.drop([URL(fileURLWithPath: "/System/Applications/Chess.app"), URL(fileURLWithPath: "/System/Applications/Maps.app")], into: folder)
            }
        }
        repeatStep("look for full screen 200 times", 200) { _ in MyDock.shared.lookForFullScreen() }
        repeatStep("200 apps in My Dock", 1) { _ in
            let apps = AppIndex.read().prefix(200).map(\.path)
            settings.change { $0.myDock.isOn = true; $0.myDock.entries = apps.map(DockEntry.app) }
        }
        // The same steps three times: memory that keeps growing each round is a leak, one step up is a cache.
        let oneRound = steps
        steps = []
        for round in 1...3 {
            steps += oneRound
            steps.append(("round \(round)", { print("after round \(round): \(memory()) MB") }))
        }
        var index = 0
        let start = Date()
        func next() {
            guard index < steps.count else {
                Search.shared.hide()
                // Let everything that was scheduled finish, then measure.
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    let last = memory()
                    print("steps: \(steps.count) in \(String(format: "%.1f", Date().timeIntervalSince(start))) s")
                    print("memory: \(first) MB → \(last) MB")
                    print("My Dock tiles: \(MyDock.shared.tiles.count), icon size: \(MyDock.shared.size)")
                    let folders = settings.values.myDock.entries.filter(\.isFolder)
                    print("folder apps never twice: \(folders.allSatisfy { Set($0.apps).count == $0.apps.count }), full screen: \(MyDock.shared.inFullScreen)")
                    print("hide the real Dock: \(settings.values.myDock.hidesRealDock), hiding before: \(String(describing: settings.values.myDock.realHidingBefore))")
                    settings.saveNow()
                    let saved = AppSettings(file: settings.file).values
                    print("saved the last values: \(saved.language == settings.values.language && saved.myDock.entries.count == settings.values.myDock.entries.count && saved.profiles == settings.values.profiles)")
                    print("stress test done")
                    if ProcessInfo.processInfo.environment["DOCKIKO_STRESS_STAY"] == nil { exit(0) }
                }
                return
            }
            steps[index].1()
            index += 1
            // As fast as a hand: every 15 ms.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.015, execute: next)
        }
        next()
    }
}
#endif
