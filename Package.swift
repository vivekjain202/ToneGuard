// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ToneGuard",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "ToneGuard", targets: ["ToneGuard"])
    ],
    targets: [
        .executableTarget(name: "ToneGuard"),
        .testTarget(name: "ToneGuardTests", dependencies: ["ToneGuard"])
    ]
)
