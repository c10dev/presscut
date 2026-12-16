// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PressCutMac",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "PressCutMac", targets: ["PressCutMac"])
    ],
    targets: [
        .executableTarget(
            name: "PressCutMac",
            path: "Sources/PressCutMac"
        )
    ]
)
