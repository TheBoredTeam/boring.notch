// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BoringNotchAIUsage",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "boringnotch-usage", targets: ["UsageReader"])],
    dependencies: [.package(url: "https://github.com/apple/swift-protobuf.git", exact: "1.29.0")],
    targets: [
        .target(name: "UsageSnapshot"),
        .executableTarget(
            name: "UsageReader",
            dependencies: ["UsageSnapshot", .product(name: "SwiftProtobuf", package: "swift-protobuf")]
        ),
        .testTarget(name: "UsageReaderTests", dependencies: ["UsageReader", "UsageSnapshot"]),
    ]
)
