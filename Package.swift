// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SwiftDBF",
    platforms: [
        .macOS(.v12)
    ],
    targets: [
        .target(
            name: "DBFCore",
            path: "Sources/DBFCore"
        ),
        .executableTarget(
            name: "SwiftDBF",
            dependencies: ["DBFCore"],
            path: "Sources/SwiftDBF"
        )
    ]
)
