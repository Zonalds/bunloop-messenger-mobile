// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BunloopMessenger",
    platforms: [.iOS(.v16)],
    products: [.library(name: "BunloopMessenger", targets: ["BunloopMessenger"])],
    targets: [.target(name: "BunloopMessenger")]
)
