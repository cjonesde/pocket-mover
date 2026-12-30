// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PocketMover",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "MoverCore"),
        .target(name: "MoverUI", dependencies: ["MoverCore"]),
        .executableTarget(name: "PocketMover", dependencies: ["MoverCore", "MoverUI"]),
        .executableTarget(name: "RenderAssets", dependencies: ["MoverCore", "MoverUI"]),
        .testTarget(name: "MoverCoreTests", dependencies: ["MoverCore"]),
        .testTarget(name: "MoverUITests", dependencies: ["MoverCore", "MoverUI"]),
    ]
)
