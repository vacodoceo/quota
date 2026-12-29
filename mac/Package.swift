// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Cuota",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "UsageKit"),
        .executableTarget(name: "Cuota", dependencies: ["UsageKit"]),
        .testTarget(name: "UsageKitTests", dependencies: ["UsageKit"]),
    ]
)
