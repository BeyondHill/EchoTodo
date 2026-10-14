// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TaskloomCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "TaskloomCore", targets: ["TaskloomCore"])],
    targets: [
        .target(name: "TaskloomCore"),
        .testTarget(name: "TaskloomCoreTests", dependencies: ["TaskloomCore"])
    ]
)
