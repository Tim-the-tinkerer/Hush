// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Hush",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "Hush", targets: ["Hush"]),
    ],
    targets: [
        .executableTarget(
            name: "Hush",
            path: "Sources/Hush",
            linkerSettings: [
                .linkedFramework("AppKit"),
            ]
        ),
    ]
)
