import Foundation

struct Coordinates: Codable, Equatable, Sendable {
    let latitude: Double
    let longitude: Double

    var isValid: Bool {
        (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }

    func offset(from center: Self) -> FlightOffset {
        let radians = Double.pi / 180
        let originLatitude = center.latitude * radians
        let targetLatitude = latitude * radians
        let deltaLongitude = ((longitude - center.longitude) * radians).remainder(dividingBy: 2 * .pi)
        let halfLatitude = sin((targetLatitude - originLatitude) / 2)
        let halfLongitude = sin(deltaLongitude / 2)
        let haversine = halfLatitude * halfLatitude
            + cos(originLatitude) * cos(targetLatitude) * halfLongitude * halfLongitude
        let distance = 2 * 3_440.065 * asin(sqrt(min(1, max(0, haversine))))
        let bearing = atan2(
            sin(deltaLongitude) * cos(targetLatitude),
            cos(originLatitude) * sin(targetLatitude) - sin(originLatitude) * cos(targetLatitude) * cos(deltaLongitude)
        )
        return FlightOffset(east: sin(bearing) * distance, north: cos(bearing) * distance)
    }
}

extension Coordinates {
    /// The point `offset` NM east and north of this one; accurate enough within the app's 250 NM radius.
    func moved(by offset: FlightOffset) -> Coordinates {
        let latitude = self.latitude + offset.north / 60
        let scale = max(0.01, cos(latitude * .pi / 180))
        var longitude = self.longitude + offset.east / (60 * scale)
        if longitude > 180 { longitude -= 360 } else if longitude < -180 { longitude += 360 }
        return Coordinates(latitude: min(90, max(-90, latitude)), longitude: longitude)
    }
}

struct FlightOffset: Equatable, Sendable {
    let east: Double
    let north: Double

    var distance: Double { hypot(east, north) }

    func interpolated(to end: Self, fraction: Double) -> Self {
        Self(east: east + (end.east - east) * fraction, north: north + (end.north - north) * fraction)
    }
}

struct FlightSettings: Codable, Equatable, Sendable {
    static let radii = 2...250
    var center: Coordinates
    var radius: Int = 25

    var isValid: Bool { center.isValid && Self.radii.contains(radius) }
}
