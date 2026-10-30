// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "EchoTodoCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "EchoTodoCore", targets: ["EchoTodoCore"])],
    targets: [
        .target(name: "EchoTodoCore"),
        .testTarget(name: "EchoTodoCoreTests", dependencies: ["EchoTodoCore"])
    ]
)
