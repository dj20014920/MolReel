// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "ReelDimCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "ReelDimCore", targets: ["ReelDimCore"]),
        .library(name: "ReelDimSim", targets: ["ReelDimSim"]),
        .library(name: "ReelDimEngine", targets: ["ReelDimEngine"]),
        .executable(name: "reeldim-replay", targets: ["reeldim-replay"]),
    ],
    targets: [
        .target(name: "ReelDimCore"),
        .target(name: "ReelDimSim", dependencies: ["ReelDimCore"]),
        .target(name: "ReelDimEngine", dependencies: ["ReelDimCore"], linkerSettings: [.linkedLibrary("sqlite3")]),
        .executableTarget(name: "reeldim-replay", dependencies: ["ReelDimSim"]),
        .testTarget(name: "ReelDimCoreTests", dependencies: ["ReelDimCore", "ReelDimSim"]),
        .testTarget(name: "ReelDimEngineTests", dependencies: ["ReelDimEngine", "ReelDimCore"]),
    ]
)
