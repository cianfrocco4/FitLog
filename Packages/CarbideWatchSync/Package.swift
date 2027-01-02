// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CarbideWatchSync",
    platforms: [
        .iOS(.v17),
        .watchOS(.v10),
        .macOS(.v14),
    ],
    products: [
        .library(name: "CarbideWatchSync", targets: ["CarbideWatchSync"]),
    ],
    targets: [
        .target(
            name: "CarbideWatchSync",
            path: "Sources/CarbideWatchSync"
        ),
        .testTarget(
            name: "CarbideWatchSyncTests",
            dependencies: ["CarbideWatchSync"],
            path: "Tests/CarbideWatchSyncTests"
        ),
    ]
)
