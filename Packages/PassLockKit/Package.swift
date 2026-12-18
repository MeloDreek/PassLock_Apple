// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PassLockKit",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [
        .library(name: "PassLockKit", targets: ["PassLockKit"])
    ],
    dependencies: [
        .package(url: "https://github.com/iAmMccc/SmartCodable.git", exact: "7.0.1")
    ],
    targets: [
        .target(name: "PassLockKit", dependencies: ["SmartCodable"]),
        .testTarget(name: "PassLockKitTests", dependencies: ["PassLockKit"])
    ]
)
