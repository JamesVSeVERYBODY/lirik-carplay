// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LirikCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "LirikCore", targets: ["LirikCore"])],
    targets: [
        .target(name: "LirikCore"),
        .testTarget(name: "LirikCoreTests", dependencies: ["LirikCore"]),
    ]
)
