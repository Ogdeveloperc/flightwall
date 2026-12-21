import Foundation

/// A local diary of what has flown past: types, airlines and each day's records. Nothing leaves the Mac.
struct SightingLog: Codable, Equatable, Sendable {
    struct DayStats: Codable, Equatable, Sendable {
        var ids: Set<String> = []
        var highest: Double = 0
        var highestLabel: String?
        var closest: Double?
        var closestLabel: String?
    }

    var types: [String: Int] = [:]
    var airlines: [String: Int] = [:]
    var days: [String: DayStats] = [:]

    enum Discovery: Equatable, Sendable {
        case newType(String)
        case newAirline(String)
    }

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Notes one aircraft. Returns what is seen for the first time, once per aircraft per day.
    mutating func record(_ flight: AircraftObservation, distance: Double, at date: Date, calendar: Calendar = .current) -> [Discovery] {
        let key = Self.dayKey(date, calendar: calendar)
        var day = days[key] ?? DayStats()
        defer {
            days[key] = day
            if days.count > 60 { days.keys.sorted().dropLast(60).forEach { days.removeValue(forKey: $0) } }
        }
        if let altitude = flight.altitude, altitude > day.highest {
            day.highest = altitude
            day.highestLabel = flight.label
        }
        if distance < (day.closest ?? .infinity) {
            day.closest = distance
            day.closestLabel = flight.label
        }
        guard day.ids.insert(flight.id).inserted else { return [] }
        var found: [Discovery] = []
        if let type = flight.aircraftType?.uppercased() {
            if types[type] == nil { found.append(.newType(type)) }
            types[type, default: 0] += 1
        }
        if let callsign = flight.callsign?.uppercased(), callsign.count > 3, callsign.prefix(3).allSatisfy(\.isLetter),
           callsign.dropFirst(3).first?.isNumber == true {
            let code = String(callsign.prefix(3))
            if airlines[code] == nil { found.append(.newAirline(code)) }
            airlines[code, default: 0] += 1
        }
        return found
    }

    func summary(for date: Date, calendar: Calendar = .current) -> String? {
        guard let day = days[Self.dayKey(date, calendar: calendar)], !day.ids.isEmpty else { return nil }
        var parts = [L("Bugün %d uçak", day.ids.count)]
        if day.highest > 0, let label = day.highestLabel {
            parts.append(L("en yüksek %@ ft (%@)", Int(day.highest).formatted(), label))
        }
        if let closest = day.closest, let label = day.closestLabel {
            parts.append(L("en yakın %@ NM (%@)", closest.formatted(.number.precision(.fractionLength(1))), label))
        }
        return parts.joined(separator: " · ")
    }

    static var fileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("Flightwall/sightings.json")
    }

    static func load() -> SightingLog {
        guard let url = fileURL, let data = try? Data(contentsOf: url),
              let log = try? JSONDecoder().decode(SightingLog.self, from: data) else { return SightingLog() }
        return log
    }

    func save() {
        guard let url = Self.fileURL else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(self) { try? data.write(to: url, options: .atomic) }
    }
}

/// Recent poll results kept in memory so the last hour can be replayed quickly.
struct ReplayBuffer: Sendable {
    struct Frame: Sendable {
        let time: Date
        let flights: [AircraftObservation]
    }

    private(set) var frames: [Frame] = []
    var maxAge: TimeInterval = 3600
    /// At most one frame per this many seconds, so an hour stays under 120 frames.
    var minSpacing: TimeInterval = 30

    mutating func append(_ flights: [AircraftObservation], at time: Date) {
        if let last = frames.last, time.timeIntervalSince(last.time) < minSpacing { return }
        frames.append(Frame(time: time, flights: flights))
        frames.removeAll { time.timeIntervalSince($0.time) > maxAge }
    }

    mutating func clear() { frames.removeAll() }

    /// The frame that was current `elapsed` seconds into a replay that starts at the oldest frame.
    func frame(atFraction fraction: Double) -> Frame? {
        guard !frames.isEmpty else { return nil }
        let index = Int((Double(frames.count - 1) * min(max(fraction, 0), 1)).rounded())
        return frames[index]
    }
}
