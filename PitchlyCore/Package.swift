// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PitchlyCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "PitchlyCore", targets: ["PitchlyCore"])],
    targets: [
        .target(name: "PitchlyCore"),
        .testTarget(name: "PitchlyCoreTests", dependencies: ["PitchlyCore"]),
    ]
)
