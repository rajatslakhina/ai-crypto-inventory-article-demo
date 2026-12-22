// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CryptoInventory",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CryptoInventory", targets: ["CryptoInventory"]),
        // A command-line checker for CI and for your own repo. Not an app.
        .executable(name: "cbom-check", targets: ["cbom-check"])
    ],
    targets: [
        .target(name: "CryptoInventory"),
        .executableTarget(name: "cbom-check", dependencies: ["CryptoInventory"]),
        .testTarget(name: "CryptoInventoryTests", dependencies: ["CryptoInventory"])
    ]
)
