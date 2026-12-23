import AppKit

/// A new GitHub issue with the facts that help to find a bug. Nothing about the person: no name, no files, no apps.
enum ProblemReport {
    static func facts() -> String {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        var chip = "Intel"
        #if arch(arm64)
        chip = "Apple silicon"
        #endif
        let s = AppSettings.shared.values
        return """
        - Dockiko: \(AppInfo.version) (\(AppInfo.build))
        - macOS: \(os.majorVersion).\(os.minorVersion).\(os.patchVersion) (\(chip))
        - My Dock: \(s.myDock.isOn ? "on, \(s.myDock.edge.rawValue), \(s.myDock.theme.rawValue)" : "off")
        - Search bar: \(s.search.isOn ? "on" : "off")
        """
    }

    static var url: URL {
        let body = """
        **What happened?**


        **What did you expect?**


        ---
        \(facts())
        """
        var c = URLComponents(string: "https://github.com/\(Updater.repository)/issues/new")!
        c.queryItems = [URLQueryItem(name: "body", value: body)]
        return c.url ?? URL(string: "https://github.com/\(Updater.repository)/issues")!
    }
}
