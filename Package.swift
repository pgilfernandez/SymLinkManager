// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SymlinkManager",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "SymlinkManager", targets: ["SymlinkManager"])],
    targets: [
        .target(name: "SymlinkCore"),
        .executableTarget(name: "SymlinkManager", dependencies: ["SymlinkCore"]),
        .testTarget(name: "SymlinkCoreTests", dependencies: ["SymlinkCore"])
    ]
)
