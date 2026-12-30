// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LajuKit",
    platforms: [.iOS("18.0"), .macOS("15.0")],
    products: [.library(name: "LajuKit", targets: ["LajuKit"])],
    targets: [
        .target(name: "LajuKit", resources: [.process("Fonts")]),
        .testTarget(name: "LajuKitTests", dependencies: ["LajuKit"], resources: [.copy("polar.json")]),
    ]
)
