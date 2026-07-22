// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "CodexDockPet",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "CodexDockPetCore", targets: ["CodexDockPetCore"]),
        .executable(name: "CodexDockPet", targets: ["CodexDockPet"]),
    ],
    targets: [
        .target(name: "CodexDockPetCore"),
        .executableTarget(
            name: "CodexDockPet",
            dependencies: ["CodexDockPetCore"]
        ),
        .testTarget(
            name: "CodexDockPetCoreTests",
            dependencies: ["CodexDockPetCore"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
