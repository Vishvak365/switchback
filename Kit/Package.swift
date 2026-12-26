// swift-tools-version: 6.0
import PackageDescription

// The kit is split so that each piece can be tested, replaced or reused alone.
//
//   RideCore    physics, routes, workouts, metrics, FIT. No Apple UI or I/O frameworks.
//   SensorKit   Bluetooth and Wi-Fi sensors and trainers.
//   GroupRide   multiplayer. The transport is a protocol, so the backend can change.
//   ShareKit    sending rides to Strava.
//   WorldKit    turns a route into a deterministic world. CPU only.
//   RenderKit   the Metal renderer.
//   SoundKit    turns the ride into sound. Works without loudspeakers, so tests and films can use it.
let swift5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "SwitchbackKit",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "SwitchbackKit", targets: ["RideCore", "SensorKit", "GroupRide", "ShareKit", "WorldKit", "RenderKit", "SoundKit"]),
        .executable(name: "switchback-relay", targets: ["switchback-relay"]),
        .executable(name: "switchback-shot", targets: ["switchback-shot"]),
        .executable(name: "switchback-sound", targets: ["switchback-sound"]),
    ],
    targets: [
        .target(name: "RideCore", swiftSettings: swift5),
        .target(name: "SensorKit", dependencies: ["RideCore"], swiftSettings: swift5),
        .target(name: "GroupRide", dependencies: ["RideCore"], swiftSettings: swift5),
        .target(name: "ShareKit", dependencies: ["RideCore"], swiftSettings: swift5),
        .target(name: "WorldKit", dependencies: ["RideCore"], swiftSettings: swift5),
        .target(name: "RenderKit", dependencies: ["RideCore", "WorldKit"],
                resources: [.copy("Shaders")],
                swiftSettings: swift5),
        // Sound has a deadline every few milliseconds, so it is optimised even while the rest is being debugged.
        .target(name: "SoundKit", dependencies: ["RideCore"], swiftSettings: swift5 + [.unsafeFlags(["-O"])]),
        .executableTarget(name: "switchback-sound", dependencies: ["SoundKit"], swiftSettings: swift5),
        .executableTarget(name: "switchback-relay", dependencies: ["GroupRide"], swiftSettings: swift5),
        .executableTarget(name: "switchback-shot", dependencies: ["RenderKit"], swiftSettings: swift5),
        .testTarget(name: "RideCoreTests", dependencies: ["RideCore"], swiftSettings: swift5),
        .testTarget(name: "SensorKitTests", dependencies: ["SensorKit"], swiftSettings: swift5),
        .testTarget(name: "GroupRideTests", dependencies: ["GroupRide"], swiftSettings: swift5),
        .testTarget(name: "ShareKitTests", dependencies: ["ShareKit"], swiftSettings: swift5),
        .testTarget(name: "RenderKitTests", dependencies: ["RenderKit"], swiftSettings: swift5),
        .testTarget(name: "SoundKitTests", dependencies: ["SoundKit"], swiftSettings: swift5),
        .testTarget(name: "WorldKitTests", dependencies: ["WorldKit"], swiftSettings: swift5),
    ]
)
