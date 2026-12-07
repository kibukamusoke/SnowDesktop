// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SnowDesktop",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "SnowDesktop",
            path: "Sources/SnowDesktop"
        )
    ]
)
