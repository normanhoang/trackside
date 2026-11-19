// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TransitCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "TransitCore", targets: ["TransitCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-protobuf.git", from: "1.28.0"),
    ],
    targets: [
        .target(
            name: "TransitCore",
            dependencies: [.product(name: "SwiftProtobuf", package: "swift-protobuf")],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "TransitCoreTests",
            dependencies: ["TransitCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
