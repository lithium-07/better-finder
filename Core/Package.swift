// swift-tools-version:6.0
import PackageDescription

// File classification, noise filters, search parsing and recents rules: everything testable
// without a UI. Kept in its own package so `swift test` works with the Command Line Tools alone
// (Swift Testing's macros fail to load when a SwiftUI app target shares the package).
let package = Package(
    name: "BetterFinderCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "BetterFinderCore", targets: ["BetterFinderCore"]),
    ],
    targets: [
        .target(name: "BetterFinderCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(
            name: "BetterFinderCoreTests",
            dependencies: ["BetterFinderCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
