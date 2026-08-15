// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Nexus",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Nexus",
            path: "Nexus"
        )
    ],
    swiftLanguageVersions: [.v5]
)
