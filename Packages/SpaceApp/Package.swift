// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SpaceApp",
    platforms: [.iOS(.v18)],
    products: [.library(name: "SpaceApp", targets: ["SpaceApp"])],
    dependencies: [
        .package(path: "../SpaceKit"),
        // The OpenID Foundation's client. Sign-in is not something to write ourselves.
        .package(url: "https://github.com/openid/AppAuth-iOS.git", exact: "3.1.0"),
    ],
    targets: [
        .target(name: "SpaceUI", dependencies: [
            .product(name: "SpaceCore", package: "SpaceKit"),
            .product(name: "SpaceNetworking", package: "SpaceKit"),
        ]),
        .target(name: "SpaceSignIn", dependencies: [
            .product(name: "SpaceAuth", package: "SpaceKit"),
            .product(name: "SpaceNetworking", package: "SpaceKit"),
            .product(name: "AppAuth", package: "AppAuth-iOS"),
        ]),
        .target(name: "SpaceApp", dependencies: [
            "SpaceUI", "SpaceSignIn",
            .product(name: "SpaceServices", package: "SpaceKit"),
        ]),
    ]
)
