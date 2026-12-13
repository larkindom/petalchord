// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "PetalchordKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "PetalchordKit", targets: ["PetalchordKit"])],
    targets: [
        .target(name: "PetalchordKit"),
        // A Mac window around the same screen: `swift run PetalchordMac` to try it (and its MIDI out) without Xcode.
        .executableTarget(name: "PetalchordMac", dependencies: ["PetalchordKit"]),
        .testTarget(name: "PetalchordKitTests", dependencies: ["PetalchordKit"]),
    ]
)
