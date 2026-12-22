// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Sipmeter",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Sipmeter", path: "Sources/Sipmeter", swiftSettings: [.swiftLanguageMode(.v5)])
    ]
)
