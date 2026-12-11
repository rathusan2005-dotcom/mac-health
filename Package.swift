// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacHealth",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "MacHealthCore", targets: ["MacHealthCore"]),
        .executable(name: "MacHealthApp", targets: ["MacHealthApp"])
    ],
    targets: [
        .target(
            name: "MacHealthCore",
            path: "Sources/MacHealthCore"
        ),
        .executableTarget(
            name: "MacHealthApp",
            dependencies: ["MacHealthCore"],
            path: "Sources/MacHealthApp"
        ),
        .testTarget(
            name: "MacHealthCoreTests",
            dependencies: ["MacHealthCore"],
            path: "Tests/MacHealthCoreTests"
        )
    ]
)
