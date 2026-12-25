// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RokuRemote",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "RokuRemote", targets: ["RokuRemote"])],
    targets: [
        .target(name: "RokuKit"),
        .executableTarget(name: "RokuRemote", dependencies: ["RokuKit"]),
        .testTarget(name: "RokuKitTests", dependencies: ["RokuKit"]),
    ]
)
