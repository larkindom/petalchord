// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PetalchordKit",
    platforms: [.iOS(.v18), .macOS(.v15)],   // M2DX-Core's minimums
    products: [.library(name: "PetalchordKit", targets: ["PetalchordKit"])],
    dependencies: [
        // the DX7 engine: Apache-2.0, original presets, no Yamaha ROM voices
        .package(url: "https://github.com/hakaru/M2DX-Core.git", from: "1.25.0"),
    ],
    targets: [
        .target(name: "PetalchordKit", dependencies: [.product(name: "M2DXCore", package: "M2DX-Core")]),
        // A Mac window around the same screen: `swift run PetalchordMac` to try it (and its MIDI out) without Xcode.
        .executableTarget(name: "PetalchordMac", dependencies: ["PetalchordKit"]),
        .testTarget(name: "PetalchordKitTests", dependencies: ["PetalchordKit", .product(name: "M2DXCore", package: "M2DX-Core")]),
    ],
    swiftLanguageModes: [.v5]   // the audio and MIDI code predates strict concurrency checking
)
