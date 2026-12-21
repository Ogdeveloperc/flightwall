import Foundation
import os

struct ADSBClient: Sendable {
    enum Failure: Error {
        case invalidResponse
        case http(Int)
        case rateLimited(until: Date)
    }

    /// Open ADS-B feeds that share the readsb JSON format. airplanes.live now needs an API key, so it is left out.
    enum Source: String, CaseIterable, Sendable {
        case auto, adsbFi, adsbLol

        var title: String {
            switch self {
            case .auto: L("Otomatik (adsb.fi, olmazsa adsb.lol)")
            case .adsbFi: "adsb.fi"
            case .adsbLol: "adsb.lol"
            }
        }

        var name: String { self == .adsbLol ? "adsb.lol" : "adsb.fi" }

        func url(latitude: String, longitude: String, radius: Int) -> URL {
            switch self {
            case .adsbLol: URL(string: "https://api.adsb.lol/v2/point/\(latitude)/\(longitude)/\(radius)")!
            default: URL(string: "https://opendata.adsb.fi/api/v3/lat/\(latitude)/lon/\(longitude)/dist/\(radius)")!
            }
        }
    }

    private static let fiBlockedUntil = OSAllocatedUnfairLock(initialState: Date.distantPast)

    /// Tries the chosen feed; in automatic mode a failing adsb.fi hands over to adsb.lol.
    func nearby(_ settings: FlightSettings, source: Source) async throws -> (aircraft: [AircraftObservation], used: Source) {
        switch source {
        case .auto:
            // adsb.fi said "too many requests": use adsb.lol until the ban time has passed.
            if Self.fiBlockedUntil.withLock({ $0 }) > .now {
                return (try await nearby(settings, from: .adsbLol), .adsbLol)
            }
            do {
                return (try await nearby(settings, from: .adsbFi), .adsbFi)
            } catch is CancellationError {
                throw CancellationError()
            } catch let primary {
                if case Failure.rateLimited(let until) = primary { Self.fiBlockedUntil.withLock { $0 = until } }
                do { return (try await nearby(settings, from: .adsbLol), .adsbLol) } catch { throw primary }
            }
        default:
            return (try await nearby(settings, from: source), source)
        }
    }

    func nearby(_ settings: FlightSettings, from source: Source = .adsbFi) async throws -> [AircraftObservation] {
        guard settings.isValid else { throw Failure.invalidResponse }
        let center = settings.center
        // Fixed-point text avoids exponent notation near 0, and three decimals (~110 m) is all the query needs.
        let latitude = String(format: "%.3f", center.latitude)
        let longitude = String(format: "%.3f", center.longitude)
        let url = source.url(latitude: latitude, longitude: longitude, radius: settings.radius)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw Failure.invalidResponse }
        let now = Date.now
        if http.statusCode == 429 {
            throw Failure.rateLimited(until: Self.retryDate(http.value(forHTTPHeaderField: "Retry-After"), now: now))
        }
        guard http.statusCode == 200 else { throw Failure.http(http.statusCode) }
        return try Self.decode(data, settings: settings, receivedAt: now)
    }

    static func retryDate(_ header: String?, now: Date) -> Date {
        let nextMinute = now.addingTimeInterval(60)
        guard let header else { return nextMinute }
        if let delay = Double(header), delay.isFinite, delay >= 0 {
            return now.addingTimeInterval(max(15, delay))
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: header).map { max(now.addingTimeInterval(15), $0) } ?? nextMinute
    }

    static func decode(_ data: Data, settings: FlightSettings, receivedAt: Date) throws -> [AircraftObservation] {
        let response = try JSONDecoder().decode(Response.self, from: data)
        if let message = response.msg, message != "No error" {
            throw Failure.invalidResponse
        }
        let stamp = response.now > 100_000_000_000 ? response.now / 1000 : response.now
        guard stamp.isFinite else { throw Failure.invalidResponse }
        // A response is fresh when it arrives. If the Mac's clock disagrees with the server by minutes,
        // trust the arrival time instead of rejecting good data.
        let serverTime = Date(timeIntervalSince1970: stamp)
        let sampledAt = abs(serverTime.timeIntervalSince(receivedAt)) < 120 ? serverTime : receivedAt
        var aircraft: [String: AircraftObservation] = [:]
        for record in response.ac {
            guard let observation = record.observation(settings: settings, sampledAt: sampledAt),
                  (-10...45).contains(receivedAt.timeIntervalSince(observation.observedAt)) else { continue }
            if let previous = aircraft[observation.id], previous.observedAt > observation.observedAt { continue }
            aircraft[observation.id] = observation
        }
        return aircraft.values.sorted { $0.position.distance < $1.position.distance }
    }

    private struct Response: Decodable {
        let ac: [Record]
        let now: Double
        let msg: String?
    }

    private struct Record: Decodable {
        private enum Field: String, CodingKey {
            case hex, flight, r, t, desc, lat, lon, gs, track, ground, squawk, emergency
            case mach, ias, wd, ws, oat, category, year, dbFlags, ownOp
            case targetAltitude = "nav_altitude_mcp"
            case baroRate = "baro_rate"
            case geometricRate = "geom_rate"
            case altitude = "alt_baro"
            case geometricAltitude = "alt_geom"
            case positionAge = "seen_pos"
            case trueHeading = "true_heading"
            case magneticHeading = "mag_heading"
        }

        private let values: KeyedDecodingContainer<Field>

        init(from decoder: Decoder) throws {
            values = try decoder.container(keyedBy: Field.self)
        }

        func observation(settings: FlightSettings, sampledAt: Date) -> AircraftObservation? {
            guard let id = text(.hex)?.lowercased(),
                  id.trimmingCharacters(in: CharacterSet(charactersIn: "~")).count == 6,
                  id.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) || $0 == 126 }),
                  let lat = number(.lat), let lon = number(.lon),
                  let age = number(.positionAge), (0...45).contains(age),
                  text(.altitude)?.lowercased() != "ground",
                  (try? values.decode(Bool.self, forKey: .ground)) != true else { return nil }
            let coordinates = Coordinates(latitude: lat, longitude: lon)
            guard coordinates.isValid else { return nil }
            let position = coordinates.offset(from: settings.center)
            guard position.distance <= Double(settings.radius) else { return nil }
            let heading = direction(.trueHeading).map { AircraftObservation.Heading(degrees: $0, reference: .trueNorth) }
                ?? direction(.magneticHeading).map { AircraftObservation.Heading(degrees: $0, reference: .magneticNorth) }
            return AircraftObservation(
                id: id,
                callsign: text(.flight),
                registration: text(.r),
                aircraftType: text(.desc) ?? text(.t),
                position: position,
                course: direction(.track),
                heading: heading,
                altitude: number(.altitude) ?? number(.geometricAltitude),
                speed: number(.gs),
                observedAt: sampledAt.addingTimeInterval(-age),
                verticalRate: number(.baroRate) ?? number(.geometricRate),
                squawk: text(.squawk),
                emergency: text(.emergency),
                mach: number(.mach).flatMap { (0.1...1.5).contains($0) ? $0 : nil },
                indicatedSpeed: number(.ias),
                targetAltitude: number(.targetAltitude),
                windDirection: direction(.wd),
                windSpeed: number(.ws),
                outsideTemperature: number(.oat),
                category: text(.category),
                databaseFlags: number(.dbFlags).map { Int($0) },
                operatorName: text(.ownOp),
                buildYear: number(.year).map { Int($0) }
            )
        }

        private func text(_ key: Field) -> String? {
            guard let text = (try? values.decode(String.self, forKey: key))?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else { return nil }
            return text
        }

        private func number(_ key: Field) -> Double? {
            let value = (try? values.decode(Double.self, forKey: key)) ?? text(key).flatMap(Double.init)
            return value.flatMap { $0.isFinite ? $0 : nil }
        }

        private func direction(_ key: Field) -> Double? {
            number(key).flatMap { (0...360).contains($0) ? $0 : nil }
        }
    }
}
