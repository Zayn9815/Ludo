// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LudoCore",
    platforms: [
        .iOS(.v18),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "LudoCore",
            targets: ["LudoCore"]
        )
    ],
    targets: [
        .target(
            name: "LudoCore",
            dependencies: []
        ),
        .testTarget(
            name: "LudoCoreTests",
            dependencies: ["LudoCore"]
        )
    ]
)
