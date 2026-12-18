// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LudoOnlineKit",
    platforms: [
        .iOS(.v18),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "LudoOnlineKit",
            targets: ["LudoOnlineKit"]
        )
    ],
    targets: [
        .target(
            name: "LudoOnlineKit",
            dependencies: []
        ),
        .testTarget(
            name: "LudoOnlineKitTests",
            dependencies: ["LudoOnlineKit"]
        )
    ]
)
