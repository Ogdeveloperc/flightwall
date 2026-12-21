import AppKit
import Foundation

/// Where the sun is, worked out on the device (NOAA's low-precision formulas, good to about a degree).
enum Sun {
    /// Height of the sun above the horizon, in degrees.
    static func elevation(latitude: Double, longitude: Double, at date: Date) -> Double {
        let radians = Double.pi / 180
        let n = date.timeIntervalSince1970 / 86_400 + 2_440_587.5 - 2_451_545.0
        let meanLongitude = (280.460 + 0.9856474 * n).truncatingRemainder(dividingBy: 360)
        let anomaly = ((357.528 + 0.9856003 * n).truncatingRemainder(dividingBy: 360)) * radians
        let eclipticLongitude = (meanLongitude + 1.915 * sin(anomaly) + 0.020 * sin(2 * anomaly)) * radians
        let obliquity = (23.439 - 0.0000004 * n) * radians
        let rightAscension = atan2(cos(obliquity) * sin(eclipticLongitude), cos(eclipticLongitude))
        let declination = asin(sin(obliquity) * sin(eclipticLongitude))
        let siderealHours = (18.697374558 + 24.06570982441908 * n).truncatingRemainder(dividingBy: 24)
        let hourAngle = (siderealHours * 15 + longitude) * radians - rightAscension
        let latitudeRadians = latitude * radians
        return asin(sin(latitudeRadians) * sin(declination) + cos(latitudeRadians) * cos(declination) * cos(hourAngle)) / radians
    }

    /// 0 in daylight, rising to 1 once the sun is 12° below the horizon.
    static func nightFactor(latitude: Double, longitude: Double, at date: Date) -> Double {
        min(1, max(0, -elevation(latitude: latitude, longitude: longitude, at: date) / 12))
    }
}

enum AltitudeColor {
    /// Warm near the ground, through green, to violet at the top, so height can be read at a glance.
    static func color(forFeet altitude: Double?) -> NSColor {
        let fraction = min(1, max(0, (altitude ?? 0) / 40_000))
        let hue = 0.07 + 0.72 * pow(fraction, 0.8)
        return NSColor(hue: hue, saturation: 0.75, brightness: 1, alpha: 1)
    }
}
