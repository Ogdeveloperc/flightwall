import Foundation

struct AircraftObservation: Identifiable, Equatable, Sendable {
    struct Heading: Equatable, Sendable {
        enum Reference: Equatable, Sendable {
            case trueNorth, magneticNorth
        }

        let degrees: Double
        let reference: Reference
    }

    let id: String
    let callsign: String?
    let registration: String?
    let aircraftType: String?
    let position: FlightOffset
    let course: Double?
    let heading: Heading?
    let altitude: Double?
    let speed: Double?
    let observedAt: Date
    var verticalRate: Double? = nil
    var squawk: String? = nil
    var emergency: String? = nil
    var mach: Double? = nil
    /// Indicated airspeed, kt.
    var indicatedSpeed: Double? = nil
    /// Altitude selected on the autopilot, ft.
    var targetAltitude: Double? = nil
    /// Direction the wind blows from, degrees, and its speed in kt.
    var windDirection: Double? = nil
    var windSpeed: Double? = nil
    /// Outside air temperature, °C.
    var outsideTemperature: Double? = nil
    /// ADS-B emitter category such as "A3" or "A7".
    var category: String? = nil
    var databaseFlags: Int? = nil
    var operatorName: String? = nil
    var buildYear: Int? = nil

    var isMilitary: Bool { (databaseFlags ?? 0) & 1 != 0 }
    var isHelicopter: Bool { category == "A7" }

    /// Climb or descent in ft/min, only when it is large enough to matter.
    var trend: Trend? {
        guard let verticalRate else { return nil }
        return verticalRate >= 500 ? .climbing : verticalRate <= -500 ? .descending : nil
    }

    enum Trend: Sendable { case climbing, descending }

    var emergencyDescription: String? {
        switch squawk {
        case "7700": return L("Genel acil durum (7700)")
        case "7600": return L("Telsiz arızası (7600)")
        case "7500": return L("Kaçırılma kodu (7500)")
        default:
            guard let emergency, emergency.lowercased() != "none" else { return nil }
            return L("Acil durum: %@", emergency)
        }
    }

    var label: String { callsign ?? registration ?? id.uppercased() }
}
