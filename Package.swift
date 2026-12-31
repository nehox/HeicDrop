// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HeicDrop",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "HeicDropCore", targets: ["HeicDropCore"]),
        .executable(name: "HeicDrop", targets: ["HeicDrop"])
    ],
    targets: [
        .target(
            name: "HeicDropCore"
        ),
        .executableTarget(
            name: "HeicDrop",
            dependencies: ["HeicDropCore"]
        ),
        .testTarget(
            name: "HeicDropCoreTests",
            dependencies: ["HeicDropCore"]
        )
    ]
)
