import Carbon.HIToolbox
import Foundation

/// A kind of aircraft the user wants to hear about.
struct WatchRule: Codable, Equatable, Identifiable, Sendable {
    enum Kind: String, Codable, CaseIterable, Sendable {
        case type, airline, callsign

        var title: String {
            switch self {
            case .type: L("Uçak tipi")
            case .airline: L("Havayolu")
            case .callsign: L("Çağrı kodu")
            }
        }

        var example: String {
            switch self {
            case .type: "A388"
            case .airline: "THY"
            case .callsign: "THY4"
            }
        }
    }

    var id = UUID()
    var kind: Kind
    var text: String
    /// Only when it is close and low enough to be "overhead".
    var overhead = false
}

enum Watchlist {
    static func matches(_ rule: WatchRule, _ flight: AircraftObservation, distance: Double, overheadNM: Double, overheadFeet: Double) -> Bool {
        let wanted = rule.text.trimmingCharacters(in: .whitespaces).uppercased()
        guard !wanted.isEmpty else { return false }
        let callsign = flight.callsign?.uppercased() ?? ""
        let hit: Bool
        switch rule.kind {
        case .type: hit = flight.aircraftType?.uppercased() == wanted
        case .airline: hit = wanted.count == 3 && callsign.hasPrefix(wanted) && callsign.dropFirst(3).first?.isNumber == true
        case .callsign: hit = callsign.hasPrefix(wanted)
        }
        guard hit else { return false }
        guard rule.overhead else { return true }
        guard let altitude = flight.altitude else { return false }
        return distance <= overheadNM && altitude <= overheadFeet
    }
}

/// Fixed key combinations for the global shortcuts; a recorder would need more than this is worth.
enum HotkeyChoice: String, Codable, CaseIterable, Sendable {
    case off, controlOption, controlOptionCommand, optionCommand

    var modifiers: UInt32? {
        switch self {
        case .off: nil
        case .controlOption: UInt32(controlKey | optionKey)
        case .controlOptionCommand: UInt32(controlKey | optionKey | cmdKey)
        case .optionCommand: UInt32(optionKey | cmdKey)
        }
    }

    func title(letter: String) -> String {
        switch self {
        case .off: L("Kapalı")
        case .controlOption: "⌃⌥" + letter
        case .controlOptionCommand: "⌃⌥⌘" + letter
        case .optionCommand: "⌥⌘" + letter
        }
    }
}

enum MenuBarMode: String, Codable, CaseIterable, Sendable {
    case count, nearest, off

    var title: String {
        switch self {
        case .count: L("Uçak sayısı")
        case .nearest: L("En yakın uçağın çağrı kodu")
        case .off: L("Yalnız simge")
        }
    }
}

struct LocationProfile: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var center: Coordinates
    var radius: Int
}
