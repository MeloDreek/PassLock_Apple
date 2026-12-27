// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PassLockKit",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [
        .library(name: "KakaAutoFillKit", targets: ["KakaAutoFillKit"]),
        .library(name: "PassLockKit", targets: ["PassLockKit"])
    ],
    dependencies: [
        .package(url: "https://github.com/iAmMccc/SmartCodable.git", exact: "7.0.1")
    ],
    targets: [
        .target(name: "KakaAutoFillKit"),
        .target(name: "PassLockKit", dependencies: ["SmartCodable", "KakaAutoFillKit"]),
        .testTarget(name: "PassLockKitTests", dependencies: ["PassLockKit", "KakaAutoFillKit"])
    ]
)
