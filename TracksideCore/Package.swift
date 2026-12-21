// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TracksideCore",
    platforms: [.iOS(.v17), .macOS(.v14), .watchOS(.v10)],
    products: [
        .library(name: "TracksideCore", targets: ["TracksideCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-protobuf.git", from: "1.28.0"),
    ],
    targets: [
        .target(
            name: "TracksideCore",
            dependencies: [.product(name: "SwiftProtobuf", package: "swift-protobuf")],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "TracksideCoreTests",
            dependencies: ["TracksideCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
