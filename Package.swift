// swift-tools-version: 6.2
import PackageDescription

let concurrency: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
    name: "Lately",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "LatelyCore",
            swiftSettings: concurrency,
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .executableTarget(
            name: "Lately",
            dependencies: ["LatelyCore"],
            swiftSettings: concurrency + [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "LatelyCoreTests", dependencies: ["LatelyCore"]),
    ]
)
