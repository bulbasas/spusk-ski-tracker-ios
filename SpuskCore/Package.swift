// swift-tools-version: 5.9
import PackageDescription

// All the counting, without iOS: `swift test` runs it on a simulated ski day.
// The same algorithms as `core` in the Android app, https://github.com/bulbasas/spusk-ski-tracker: change both.
let package = Package(
    name: "SpuskCore",
    platforms: [.iOS(.v17), .macOS(.v14), .watchOS(.v10)],
    products: [.library(name: "SpuskCore", targets: ["SpuskCore"])],
    targets: [
        .target(name: "SpuskCore"),
        .testTarget(name: "SpuskCoreTests", dependencies: ["SpuskCore"]),
    ]
)
