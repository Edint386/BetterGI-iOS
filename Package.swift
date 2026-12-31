// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "BetterGIForiOS",
    platforms: [.macOS(.v14), .iOS("18.0")],
    products: [.library(name: "TouchCore", targets: ["TouchCore"]),
               .executable(name: "touch-replay", targets: ["TouchReplay"])],
    targets: [
        .target(name: "TouchCore", path: "Core", resources: [.process("Resources")]),
        .executableTarget(name: "TouchReplay", dependencies: ["TouchCore"], path: "Replay"),
        .testTarget(name: "TouchCoreTests", dependencies: ["TouchCore"], path: "Tests")
    ]
)
