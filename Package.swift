// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VoloDock",
    platforms: [
        .macOS("14.2")
    ],
    products: [
        .executable(name: "VoloDock", targets: ["VoloDock"])
    ],
    targets: [
        .executableTarget(
            name: "VoloDock",
            path: "Sources/VoloDock",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("IOKit"),
                .linkedFramework("IOBluetooth"),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("QuartzCore")
            ]
        )
    ]
)
