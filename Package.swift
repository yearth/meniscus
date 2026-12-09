// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Meniscus",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "MeniscusCore", targets: ["MeniscusCore"]),
        .executable(name: "Meniscus", targets: ["Meniscus"]),
        .executable(name: "meniscus-notify", targets: ["MeniscusCLI"]),
        .executable(name: "meniscus-selftest", targets: ["MeniscusSelfTest"])
    ],
    targets: [
        .target(
            name: "MeniscusCore",
            path: "Sources/MeniscusCore"
        ),
        .executableTarget(
            name: "Meniscus",
            dependencies: ["MeniscusCore"],
            path: "Sources/Meniscus",
            exclude: ["Resources"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("ApplicationServices"),
                .linkedLibrary("sqlite3")
            ]
        ),
        .executableTarget(
            name: "MeniscusCLI",
            dependencies: ["MeniscusCore"],
            path: "Sources/MeniscusCLI"
        ),
        .executableTarget(
            name: "MeniscusSelfTest",
            dependencies: ["MeniscusCore"],
            path: "Tests/MeniscusCoreTests"
        )
    ]
)
