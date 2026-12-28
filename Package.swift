// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Doyi",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Doyi", resources: [.process("Resources")])
    ]
)
