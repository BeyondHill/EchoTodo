// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ShishiCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "ShishiCore", targets: ["ShishiCore"])],
    targets: [
        .target(name: "ShishiCore"),
        .testTarget(name: "ShishiCoreTests", dependencies: ["ShishiCore"])
    ]
)
