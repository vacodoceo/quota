// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Quota",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "UsageKit"),
        .executableTarget(name: "Quota", dependencies: ["UsageKit"]),
        .testTarget(name: "UsageKitTests", dependencies: ["UsageKit"]),
    ]
)
