// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Flightwall",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Flightwall", targets: ["Flightwall"])],
    targets: [
        .executableTarget(name: "Flightwall", resources: [.copy("AirlineLogos"), .copy("AirlineTails"), .copy("Airfields")]),
        .testTarget(name: "FlightwallTests", dependencies: ["Flightwall"]),
    ]
)
