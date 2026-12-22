import Foundation

@MainActor
final class RouteLookup {
    struct Route: Codable, Equatable, Sendable {
        struct Airport: Codable, Equatable, Sendable {
            let iata_code: String?
            let icao_code: String?
            var name: String? = nil
            var latitude: Double? = nil
            var longitude: Double? = nil

            var coordinates: Coordinates? {
                guard let latitude, let longitude else { return nil }
                let value = Coordinates(latitude: latitude, longitude: longitude)
                return value.isValid ? value : nil
            }

            var code: String? { iata_code ?? icao_code }

            /// "John F Kennedy International Airport" becomes "John F Kennedy"; the generic words are removed in any language.
            var shortName: String? { AirportName.short(name) }
        }

        struct Airline: Codable, Equatable, Sendable {
            let name: String?
            let iata: String?
            let icao: String?
            let country_iso: String?

            var flag: String? {
                guard let iso = country_iso?.uppercased(), iso.count == 2, iso.unicodeScalars.allSatisfy({ $0.isASCII }) else { return nil }
                return String(String.UnicodeScalarView(iso.unicodeScalars.compactMap { UnicodeScalar(127_397 + $0.value) }))
            }

            var code: String? {
                [iata, icao].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .first { !$0.isEmpty }
            }
        }

        let callsign_iata: String?
        let airline: Airline?

        let origin: Airport
        let destination: Airport

        /// False when the aircraft is far off the way between the two airports. Real flights follow airways
        /// and detours, so the allowance is generous: going through the aircraft's position may add 300 NM,
        /// or a quarter of the direct distance on longer routes, up to 800 NM. Even a track 400 NM to the
        /// side of a 4,000 NM route adds well under 100 NM, so real flights stay inside it.
        func fits(position: Coordinates) -> Bool {
            guard let from = origin.coordinates, let to = destination.coordinates else { return true }
            let direct = to.offset(from: from).distance
            let detour = position.offset(from: from).distance + to.offset(from: position).distance - direct
            return detour <= max(300, min(direct * 0.25, 800))
        }

        var label: String? {
            guard let departure = origin.code, let arrival = destination.code else { return nil }
            return "\(departure) → \(arrival)"
        }
    }

    private struct Envelope: Decodable {
        struct Payload: Decodable { let flightroute: Route? }
        let response: Payload
    }

    private struct Entry: Codable {
        let expiresAt: Date
        let route: Route?
    }

    private var entries: [String: Entry] = [:]
    private var pending: Set<String> = []
    private let maxInFlight = 2
    private let spacing: TimeInterval = 1.5
    private var nextRequest = Date.distantPast
    private var savedAt = Date.distantPast
    private let cacheKey = "routeCache4"

    init() {
        // Routes of a callsign rarely change within a day, so keep them across launches.
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let saved = try? JSONDecoder().decode([String: Entry].self, from: data) {
            entries = saved.filter { $0.value.expiresAt > .now }
        }
    }

    private func saveIfDue(at now: Date) {
        guard now.timeIntervalSince(savedAt) > 20 else { return }
        savedAt = now
        if let data = try? JSONEncoder().encode(entries) { UserDefaults.standard.set(data, forKey: cacheKey) }
    }

    /// The route only when it fits where the aircraft is. ADSBdb keeps callsign tables that go stale
    /// (Transavia, Turkish and others reuse lettered callsigns), so "Orly → Vienna" can turn up over İzmir.
    func route(for flight: AircraftObservation, center: Coordinates?, at now: Date) -> Route? {
        guard let route = route(for: flight.callsign, at: now) else { return nil }
        guard let center else { return route }
        return route.fits(position: center.moved(by: flight.position)) ? route : nil
    }

    func route(for callsign: String?, at now: Date) -> Route? {
        guard let callsign, let entry = entries[callsign], entry.expiresAt > now else { return nil }
        return entry.route
    }

    func lookup(_ preferredCallsigns: [String?], at now: Date, onUpdate: @escaping @MainActor () -> Void) {
        guard now >= nextRequest, pending.count < maxInFlight else { return }
        entries = entries.filter { $0.value.expiresAt > now }
        guard let callsign = preferredCallsigns.compactMap({ $0 }).first(where: isEligible) else { return }
        pending.insert(callsign)
        nextRequest = now.addingTimeInterval(spacing)
        Task {
            defer { pending.remove(callsign) }
            let url = URL(string: "https://api.adsbdb.com/v0/callsign/\(callsign)")!
            let request = URLRequest(url: url, timeoutInterval: 6)
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let http = response as? HTTPURLResponse
                let status = http?.statusCode
                if status == 429 {
                    nextRequest = ADSBClient.retryDate(http?.value(forHTTPHeaderField: "Retry-After"), now: .now)
                    return
                }
                let route = status == 200
                    ? (try? JSONDecoder().decode(Envelope.self, from: data))?.response.flightroute
                    : nil
                guard let lifetime = Self.cacheLifetime(status: status, hasRoute: route != nil) else {
                    // A server error is not an answer about this callsign: ask again later.
                    nextRequest = .now.addingTimeInterval(60)
                    return
                }
                entries[callsign] = Entry(expiresAt: .now.addingTimeInterval(lifetime), route: route)
                saveIfDue(at: .now)
                onUpdate()
            } catch {
                nextRequest = .now.addingTimeInterval(60)
            }
        }
    }

    /// How long an answer may be cached; nil when it should not be cached at all (429, 5xx, no response).
    static func cacheLifetime(status: Int?, hasRoute: Bool) -> TimeInterval? {
        switch status {
        case 200: hasRoute ? 43_200 : 1_800
        case 404: 1_800
        default: nil
        }
    }

    /// Writes the cache now, e.g. when the app quits.
    func flush() {
        savedAt = .now
        if let data = try? JSONEncoder().encode(entries) { UserDefaults.standard.set(data, forKey: cacheKey) }
    }

    private func isEligible(_ callsign: String) -> Bool {
        entries[callsign] == nil && !pending.contains(callsign) && (3...8).contains(callsign.utf8.count)
            && callsign.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) }
    }
}
