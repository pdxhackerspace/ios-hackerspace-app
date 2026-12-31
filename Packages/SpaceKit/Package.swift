// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SpaceKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "SpaceCore", targets: ["SpaceCore"]),
        .library(name: "SpaceNetworking", targets: ["SpaceNetworking"]),
        .library(name: "SpaceAuth", targets: ["SpaceAuth"]),
        .library(name: "SpaceServices", targets: ["SpaceServices"]),
    ],
    targets: [
        .target(name: "SpaceCore"),
        .target(name: "SpaceNetworking", dependencies: ["SpaceCore"]),
        .target(name: "SpaceAuth", dependencies: ["SpaceCore", "SpaceNetworking"]),
        .target(
            name: "SpaceServices",
            dependencies: ["SpaceCore", "SpaceNetworking", "SpaceAuth"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "SpaceKitTests",
            dependencies: ["SpaceCore", "SpaceNetworking", "SpaceAuth", "SpaceServices"]
        ),
    ]
)
