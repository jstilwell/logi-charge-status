// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "logi-charge-status",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.0"),
    ],
    targets: [
        .executableTarget(
            name: "logi-charge-status",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            // Sparkle.framework goes in the app's Contents/Frameworks.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "LogiChargeStatusTests", dependencies: ["logi-charge-status"]),
    ]
)
