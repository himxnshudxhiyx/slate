// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Slate",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Slate",
            path: "Sources/Slate",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "SlateTests",
            dependencies: ["Slate"],
            path: "Tests/SlateTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
