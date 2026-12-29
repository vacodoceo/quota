// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Quota",
    platforms: [.macOS(.v14)],
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", from: "2.8.0")],
    targets: [
        .target(name: "UsageKit"),
        .executableTarget(
            name: "Quota",
            dependencies: ["UsageKit", .product(name: "Sparkle", package: "Sparkle")],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "UsageKitTests", dependencies: ["UsageKit"]),
    ]
)
