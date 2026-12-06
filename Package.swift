// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "VaultPanel",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "VaultPanel", targets: ["VaultPanel"])],
    targets: [
        .target(name: "VaultPanelCore"),
        .target(name: "VaultPanelUI", dependencies: ["VaultPanelCore"]),
        .executableTarget(name: "VaultPanel", dependencies: ["VaultPanelCore", "VaultPanelUI"]),
        .testTarget(name: "VaultPanelTests", dependencies: ["VaultPanelCore", "VaultPanelUI"])
    ]
)
