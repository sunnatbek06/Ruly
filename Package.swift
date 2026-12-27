// swift-tools-version:5.9
// Only for running the game-logic tests on a Mac: `swift test`.
// The iPhone app itself is built from Ruly.xcodeproj.
import PackageDescription
let package = Package(
    name: "GameCore",
    targets: [
        .target(name: "GameCore", path: "Ruly/Core"),
        .testTarget(name: "CoreTests", dependencies: ["GameCore"], path: "Tests/CoreTests"),
    ]
)
