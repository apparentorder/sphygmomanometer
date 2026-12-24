// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Sphygmomanometer",
    platforms: [
        .macOS(.v15),
    ],
    products: [
        .library(name: "SphygmomanometerCore", targets: ["SphygmomanometerCore"]),
        .library(name: "SphygmomanometerApp", targets: ["SphygmomanometerApp"]),
        .executable(name: "Sphygmomanometer", targets: ["Sphygmomanometer"]),
    ],
    targets: [
        .target(
            name: "SphygmomanometerCore",
            resources: [.copy("Fixtures")]
        ),
        .target(
            name: "SphygmomanometerApp",
            dependencies: ["SphygmomanometerCore"]
        ),
        .executableTarget(
            name: "Sphygmomanometer",
            dependencies: ["SphygmomanometerApp", "SphygmomanometerCore"]
        ),
        .testTarget(
            name: "SphygmomanometerTests",
            dependencies: ["SphygmomanometerCore", "SphygmomanometerApp"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
