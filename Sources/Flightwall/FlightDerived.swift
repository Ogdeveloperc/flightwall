import Foundation

enum FlightPhase: Equatable {
    case departure, climbing, cruise, descending, approach

    var title: String {
        switch self {
        case .departure: L("Kalkış")
        case .climbing: L("Tırmanış")
        case .cruise: L("Seyir")
        case .descending: L("Alçalış")
        case .approach: L("Yaklaşma")
        }
    }
}

/// Figures worked out from what the feed and the route already say; nothing here needs the network.
enum FlightDerived {
    /// Phase from altitude and vertical rate. Nil when the aircraft is level at a low altitude, which says little.
    static func phase(altitude: Double?, verticalRate: Double?) -> FlightPhase? {
        guard let altitude else { return nil }
        let rate = verticalRate ?? 0
        if rate >= 300 { return altitude < 3_000 ? .departure : .climbing }
        if rate <= -300 { return altitude < 4_000 ? .approach : .descending }
        return altitude >= 25_000 ? .cruise : nil
    }

    /// Nautical miles along the great circle.
    static func distance(from a: Coordinates, to b: Coordinates) -> Double {
        let radians = Double.pi / 180
        let deltaLatitude = (b.latitude - a.latitude) * radians
        let deltaLongitude = (b.longitude - a.longitude) * radians
        let haversine = pow(sin(deltaLatitude / 2), 2)
            + cos(a.latitude * radians) * cos(b.latitude * radians) * pow(sin(deltaLongitude / 2), 2)
        return 2 * 3_440.065 * asin(min(1, sqrt(haversine)))
    }

    /// The point `offset` away from `center`, the inverse of `Coordinates.offset(from:)`.
    static func coordinates(at offset: FlightOffset, from center: Coordinates) -> Coordinates {
        let radians = Double.pi / 180
        let angular = offset.distance / 3_440.065
        let bearing = atan2(offset.east, offset.north)
        let latitude = center.latitude * radians
        let target = asin(sin(latitude) * cos(angular) + cos(latitude) * sin(angular) * cos(bearing))
        let longitude = center.longitude * radians
            + atan2(sin(bearing) * sin(angular) * cos(latitude), cos(angular) - sin(latitude) * sin(target))
        var degrees = longitude / radians
        degrees = (degrees + 540).truncatingRemainder(dividingBy: 360) - 180
        return Coordinates(latitude: target / radians, longitude: degrees)
    }

    /// Points along the great circle between two places, both ends included.
    static func path(from a: Coordinates, to b: Coordinates, steps: Int = 48) -> [Coordinates] {
        let radians = Double.pi / 180
        let (lat1, lon1, lat2, lon2) = (a.latitude * radians, a.longitude * radians, b.latitude * radians, b.longitude * radians)
        let angle = 2 * asin(min(1, sqrt(pow(sin((lat2 - lat1) / 2), 2) + cos(lat1) * cos(lat2) * pow(sin((lon2 - lon1) / 2), 2))))
        guard angle > 1e-6 else { return [a, b] }
        return (0...steps).map { index in
            let t = Double(index) / Double(steps)
            let p = sin((1 - t) * angle) / sin(angle), q = sin(t * angle) / sin(angle)
            let x = p * cos(lat1) * cos(lon1) + q * cos(lat2) * cos(lon2)
            let y = p * cos(lat1) * sin(lon1) + q * cos(lat2) * sin(lon2)
            let z = p * sin(lat1) + q * sin(lat2)
            return Coordinates(latitude: atan2(z, sqrt(x * x + y * y)) / radians, longitude: atan2(y, x) / radians)
        }
    }

    /// Time to the destination in minutes, from the straight line and the current ground speed. Nil when it would mislead.
    static func minutesToGo(remaining: Double, speed: Double?) -> Int? {
        guard let speed, speed >= 120 else { return nil }
        let minutes = remaining / speed * 60
        return minutes.isFinite && minutes >= 1 && minutes <= 20 * 60 ? Int(minutes.rounded()) : nil
    }

    static func durationText(minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return A("~\(rest) dk", "~\(rest)m") }
        return A("~\(hours) sa \(rest) dk", "~\(hours)h \(rest)m")
    }

    /// Flag emoji from the ICAO address block the aircraft's registration country owns. Nil when unknown.
    static func flag(forHex hex: String) -> String? {
        guard let value = Int(hex, radix: 16) else { return nil }
        guard let code = blocks.first(where: { $0.range.contains(value) })?.code else { return nil }
        return code.unicodeScalars.compactMap { Unicode.Scalar(127_397 + $0.value) }.map(String.init).joined()
    }

    private static let blocks: [(range: ClosedRange<Int>, code: String)] = [
        (0x008000...0x00FFFF, "ZA"), (0x010000...0x017FFF, "EG"), (0x06A000...0x06AFFF, "QA"),
        (0x0D0000...0x0D7FFF, "MX"), (0x100000...0x1FFFFF, "RU"),
        (0x300000...0x33FFFF, "IT"), (0x340000...0x37FFFF, "ES"), (0x380000...0x3BFFFF, "FR"), (0x3C0000...0x3FFFFF, "DE"),
        (0x400000...0x43FFFF, "GB"), (0x440000...0x447FFF, "AT"), (0x448000...0x44FFFF, "BE"), (0x450000...0x457FFF, "BG"),
        (0x458000...0x45FFFF, "DK"), (0x460000...0x467FFF, "FI"), (0x468000...0x46FFFF, "GR"), (0x470000...0x477FFF, "HU"),
        (0x478000...0x47FFFF, "NO"), (0x480000...0x487FFF, "NL"), (0x488000...0x48FFFF, "PL"), (0x490000...0x497FFF, "PT"),
        (0x498000...0x49FFFF, "CZ"), (0x4A0000...0x4A7FFF, "SE"), (0x4A8000...0x4AFFFF, "RO"), (0x4B0000...0x4B7FFF, "CH"),
        (0x4B8000...0x4BFFFF, "TR"), (0x4CA000...0x4CAFFF, "IE"), (0x508000...0x50FFFF, "UA"),
        (0x710000...0x717FFF, "SA"), (0x718000...0x71FFFF, "KR"), (0x730000...0x737FFF, "IR"), (0x738000...0x73FFFF, "IL"),
        (0x750000...0x757FFF, "MY"), (0x760000...0x767FFF, "PK"), (0x768000...0x76FFFF, "SG"),
        (0x780000...0x7BFFFF, "CN"), (0x7C0000...0x7FFFFF, "AU"), (0x800000...0x83FFFF, "IN"), (0x840000...0x87FFFF, "JP"),
        (0x880000...0x887FFF, "TH"), (0x896000...0x896FFF, "AE"), (0x8A0000...0x8A7FFF, "ID"),
        (0xA00000...0xAFFFFF, "US"), (0xC00000...0xC3FFFF, "CA"), (0xC80000...0xC87FFF, "NZ"),
        (0xE00000...0xE3FFFF, "AR"), (0xE40000...0xE7FFFF, "BR"),
    ]
}
