// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TrackpadZones",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "TrackpadZones", targets: ["TrackpadZones"])
    ],
    targets: [
        // C shim over the private MultitouchSupport framework (loaded with dlopen).
        .target(
            name: "CMultitouch",
            linkerSettings: [.linkedFramework("CoreFoundation")]
        ),
        // Portable core: profile model, zone engine, action metadata. No AppKit.
        .target(name: "TZCore"),
        // macOS specifics: touches, event tap, action executors.
        .target(name: "TZPlatform", dependencies: ["TZCore", "CMultitouch"]),
        // The menu bar app.
        .executableTarget(name: "TrackpadZones", dependencies: ["TZCore", "TZPlatform"]),
        .testTarget(name: "TZCoreTests", dependencies: ["TZCore"]),
        .testTarget(name: "TZPlatformTests", dependencies: ["TZPlatform", "TZCore"]),
    ]
)
