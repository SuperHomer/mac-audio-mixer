// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "mac-sound-manager",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "SoundManagerApp", targets: ["SoundManagerApp"])
    ],
    targets: [
        .executableTarget(
            name: "SoundManagerApp",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "DomainTests",
            dependencies: ["SoundManagerApp"],
            path: "Tests/DomainTests"
        ),
        .testTarget(
            name: "FeatureTests",
            dependencies: ["SoundManagerApp"],
            path: "Tests/FeatureTests"
        ),
        .testTarget(
            name: "InfrastructureTests",
            dependencies: ["SoundManagerApp"],
            path: "Tests/InfrastructureTests"
        )
    ]
)
