// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "PurrTypeVoice",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/Neywa-Labs/mlx-audio-swift.git", exact: "0.2.2")
    ],
    targets: [
        .executableTarget(name: "PurrTypeVoice", dependencies: [
            .product(name: "MLXAudioCore", package: "mlx-audio-swift"),
            .product(name: "MLXAudioSTT", package: "mlx-audio-swift")
        ])
    ],
    swiftLanguageModes: [.v5]
)
