// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LumaDialCore",
    platforms: [.macOS(.v14), .tvOS(.v17)],
    targets: [
        .target(name: "LumaDialCore", path: "Core"),
        .testTarget(name: "CoreTests", dependencies: ["LumaDialCore"], path: "Tests")
    ]
)
