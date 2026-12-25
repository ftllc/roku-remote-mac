// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RokuRemote",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "RokuRemote", targets: ["RokuRemote"])],
    targets: [
        .target(name: "RokuKit"),
        .target(name: "RokuRemoteUI", dependencies: ["RokuKit"]),
        .executableTarget(name: "RokuRemote", dependencies: ["RokuKit", "RokuRemoteUI"]),
        // Renders every screen to PNG offscreen (no window server needed), for design review without a Mac desktop.
        .executableTarget(name: "RokuRemoteSnapshots", dependencies: ["RokuKit", "RokuRemoteUI"]),
        .testTarget(name: "RokuKitTests", dependencies: ["RokuKit"]),
    ]
)
