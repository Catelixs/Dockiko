import Foundation

// Undo (⌘Z) for everything you change in the settings. A step only puts back what that step changed: a profile that
// switched by itself meanwhile, or how the real Dock was before, stays as it is.

struct SettingsHistory {
    static let maxSteps = 50
    /// Changes of the same setting this close together, such as a slider that moves, are one step.
    static let together = 1.0

    private struct Step {
        let key: AnyKeyPath?
        let before: Preferences
        var after: Preferences
        var at: TimeInterval
    }

    private var undos: [Step] = []
    private var redos: [Step] = []
    /// The last step may still grow.
    private var isOpen = false

    var canUndo: Bool { !undos.isEmpty }
    var canRedo: Bool { !redos.isEmpty }

    /// Remembers a change someone made. `key` says which setting it was; nil: always a step of its own.
    mutating func note(_ key: AnyKeyPath?, from before: Preferences, to after: Preferences, at now: TimeInterval) {
        guard before != after else { return }
        redos = []
        if isOpen, let key, let last = undos.last, last.key == key, now - last.at < Self.together {
            undos[undos.count - 1].after = after
            undos[undos.count - 1].at = now
        } else {
            undos.append(Step(key: key, before: before, after: after, at: now))
            if undos.count > Self.maxSteps { undos.removeFirst() }
        }
        isOpen = true
    }

    /// Something changed by itself: the next change of a person starts a new step.
    mutating func close() { isOpen = false }

    /// The settings one step back; nil when there is nothing left to undo.
    mutating func undo(_ now: Preferences) -> Preferences? {
        isOpen = false
        while let step = undos.popLast() {
            redos.append(step)
            if let new = Self.carry(from: step.after, to: step.before, onto: now), new != now { return new }
        }
        return nil
    }

    mutating func redo(_ now: Preferences) -> Preferences? {
        isOpen = false
        while let step = redos.popLast() {
            undos.append(step)
            if let new = Self.carry(from: step.before, to: step.after, onto: now), new != now { return new }
        }
        return nil
    }

    /// Never part of a step: Dockiko keeps these up itself.
    private static let own: Set<String> = ["knowsBasics", "realHidingBefore", "oldAutohideBefore", "recent"]

    /// What differs between two settings, put into a third. My Dock and the search bar are compared value by value.
    private static func carry(from old: Preferences, to new: Preferences, onto now: Preferences) -> Preferences? {
        func read(_ prefs: Preferences) -> [String: Any]? {
            (try? JSONEncoder().encode(prefs)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        }
        func merge(_ old: [String: Any], _ new: [String: Any], _ now: [String: Any]) -> [String: Any] {
            var result = now
            for key in Set(old.keys).union(new.keys) where !own.contains(key) {
                if ["myDock", "search"].contains(key), let a = old[key] as? [String: Any], let b = new[key] as? [String: Any], let c = now[key] as? [String: Any] {
                    result[key] = merge(a, b, c)
                } else if (old[key] as? NSObject) != (new[key] as? NSObject) {
                    result[key] = new[key]
                }
            }
            return result
        }
        guard let old = read(old), let new = read(new), let now = read(now),
              let data = try? JSONSerialization.data(withJSONObject: merge(old, new, now)) else { return nil }
        return try? JSONDecoder().decode(Preferences.self, from: data)
    }
}
