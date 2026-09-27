// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "mdview",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "mdview")
    ]
)
