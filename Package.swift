// swift-tools-version:5.9
import PackageDescription

// One program for two systems: on a Mac the menu bar app, on Linux a command. Each leaves the other's
// folder out (Sources/Seshka/Mac, Sources/Seshka/Linux); everything else is shared.
#if os(Linux)
let package = Package(
    name: "Seshka",
    targets: [
        .executableTarget(name: "Seshka", path: "Sources/Seshka", exclude: ["Mac"])
    ]
)
#else
let package = Package(
    name: "Seshka",
    platforms: [.macOS(.v14)],
    dependencies: [
        // Checks for, downloads and installs new versions.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0")
    ],
    targets: [
        .executableTarget(
            name: "Seshka",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/Seshka",
            exclude: ["Linux"]
        )
    ]
)
#endif
