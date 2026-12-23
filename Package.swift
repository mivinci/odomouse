// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Odomouse",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "Odometer"),
        .executableTarget(name: "Odomouse", dependencies: ["Odometer"], resources: [.process("Resources")]),
        .testTarget(name: "OdometerTests", dependencies: ["Odometer"])
    ]
)
