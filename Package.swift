// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DiveSky",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "DiveSky", targets: ["DiveSky"]),
        .executable(name: "divesky-bench", targets: ["DiveSkyBench"]),
    ],
    targets: [
        .target(name: "DiveSkyCore", resources: [.embedInCode("Language")]),
        .executableTarget(name: "DiveSky", dependencies: ["DiveSkyCore"]),
        .executableTarget(name: "DiveSkyBench", dependencies: ["DiveSkyCore"]),
        .testTarget(name: "DiveSkyTests", dependencies: ["DiveSkyCore", "DiveSky"]),
    ]
)
