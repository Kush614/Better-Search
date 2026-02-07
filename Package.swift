// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BetterFinder",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "BetterFinder",
            targets: ["BetterFinder"]
        )
    ],
    dependencies: [
    ],
    targets: [
        .executableTarget(
            name: "BetterFinder",
            path: "Sources/BetterFinder"
        )
    ]
)
