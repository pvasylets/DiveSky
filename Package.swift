// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Clearstep",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "Clearstep", targets: ["Clearstep"]),
        .executable(name: "clearstep-bench", targets: ["ClearstepBench"]),
    ],
    targets: [
        .target(name: "ClearstepCore"),
        .executableTarget(name: "Clearstep", dependencies: ["ClearstepCore"]),
        .executableTarget(name: "ClearstepBench", dependencies: ["ClearstepCore"]),
        .testTarget(name: "ClearstepTests", dependencies: ["ClearstepCore", "Clearstep"]),
    ]
)
