// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "BetterFinder",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "BetterFinder", targets: ["BetterFinder"]),
    ],
    dependencies: [
        .package(path: "Core"),
    ],
    targets: [
        .executableTarget(
            name: "BetterFinder",
            dependencies: [.product(name: "BetterFinderCore", package: "Core")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
