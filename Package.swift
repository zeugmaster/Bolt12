// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "Bolt12",
    platforms: [
        .iOS(.v13),
        .macOS(.v10_15),
        .watchOS(.v6),
        .tvOS(.v13)
    ],
    products: [
        .library(
            name: "Bolt12",
            targets: ["Bolt12"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/zeugmaster/Bech32Swift.git", from: "1.0.1")
    ],
    targets: [
        .target(
            name: "Bolt12",
            dependencies: [
                .product(name: "Bech32Swift", package: "Bech32Swift")
            ]
        ),
        .testTarget(
            name: "Bolt12Tests",
            dependencies: ["Bolt12"]
        )
    ]
)
