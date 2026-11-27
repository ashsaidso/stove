// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Stove",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Stove",
            path: "Sources/Stove",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
