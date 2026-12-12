// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NahtPaint",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "NahtPaint", targets: ["NahtPaint"])],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1")
    ],
    targets: [
        .target(name: "PaintCore", resources: [.process("Resources")]),
        .executableTarget(name: "NahtPaint", dependencies: ["PaintCore", .product(name: "Sparkle", package: "Sparkle")]),
        .testTarget(name: "PaintCoreTests", dependencies: ["PaintCore", .product(name: "Sparkle", package: "Sparkle")]),
        .testTarget(name: "NahtPaintTests", dependencies: ["NahtPaint"])
    ],
    swiftLanguageModes: [.v5]
)
