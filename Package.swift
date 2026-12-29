// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PeloraCore",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "PeloraCore", targets: ["PeloraCore"])
    ],
    targets: [
        .target(
            name: "PeloraCore",
            path: "Sources/PeloraCore"
        ),
        .testTarget(
            name: "PeloraCoreTests",
            dependencies: ["PeloraCore"],
            path: "Tests/PeloraCoreTests"
        )
    ]
)
