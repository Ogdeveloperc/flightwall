// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Flightwall",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Flightwall", targets: ["Flightwall"])],
    dependencies: [
        // Sparkle checks for, downloads and installs signed updates published as GitHub releases.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .executableTarget(
            name: "Flightwall",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            resources: [.copy("AirlineLogos"), .copy("AirlineTails"), .copy("Airfields")],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "FlightwallTests", dependencies: ["Flightwall"]),
    ]
)
