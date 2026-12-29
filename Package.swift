// swift-tools-version: 5.9
import PackageDescription

// Dockiko: the Dock and searching on the Mac, your own way. No other packages are needed.
let package = Package(
    name: "Dockiko",
    platforms: [.macOS(.v13)],
    targets: [.executableTarget(
        name: "Dockiko", path: "Sources/Dockiko",
        // Test builds carry their own small Info.plist with LSUIElement: macOS then never gives a test copy a tile in
        // the real Dock, not even for the first moment after it starts or after a hard quit. The app itself uses its
        // own Info.plist from build-app.sh.
        linkerSettings: [.unsafeFlags(["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist",
                                       "-Xlinker", "Resources/DebugInfo.plist"], .when(configuration: .debug))]
    )]
)
