// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Pillar",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "PillarCore", targets: ["PillarCore"]),
        .executable(name: "Pillar", targets: ["Pillar"]),
    ],
    targets: [
        // Pure, UI-free logic: models, state machines, persistence. Fully unit-testable.
        .target(name: "PillarCore"),
        // The macOS application (AppKit window management + SwiftUI views).
        .executableTarget(name: "Pillar", dependencies: ["PillarCore"]),
        .testTarget(name: "PillarCoreTests", dependencies: ["PillarCore"]),
    ]
)
