// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "QuickVault",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "QuickVault", targets: ["QuickVault"])],
    targets: [
        .target(name: "QuickVaultCore"),
        .target(name: "QuickVaultUI", dependencies: ["QuickVaultCore"]),
        .executableTarget(name: "QuickVault", dependencies: ["QuickVaultCore", "QuickVaultUI"]),
        .testTarget(name: "QuickVaultTests", dependencies: ["QuickVaultCore", "QuickVaultUI"])
    ]
)
