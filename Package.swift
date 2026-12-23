// swift-tools-version: 5.9
import PackageDescription

// Dockiko: the Dock and searching on the Mac, your own way. No other packages are needed.
let package = Package(
    name: "Dockiko",
    platforms: [.macOS(.v13)],
    targets: [.executableTarget(name: "Dockiko", path: "Sources/Dockiko")]
)
