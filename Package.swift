// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Rim",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "Rim",
            targets: ["Rim"]
        )
    ],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "Rim",
            dependencies: [],
            path: "Sources/Rim"
        )
    ]
)

