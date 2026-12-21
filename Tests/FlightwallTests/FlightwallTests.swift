import Foundation
import AppKit
import Testing
@testable import Flightwall

struct FlightwallTests {
    @Test func projectionPreservesNorthAndCrossesTheDateLine() {
        let center = Coordinates(latitude: 0, longitude: 179.9)
        let east = Coordinates(latitude: 0, longitude: -179.9).offset(from: center)
        #expect(abs(east.east - 12) < 0.1)
        #expect(abs(east.north) < 0.01)

        let north = Coordinates(latitude: 0.1, longitude: 179.9).offset(from: center)
        #expect(abs(north.east) < 0.01)
        #expect(abs(north.north - 6) < 0.1)
    }

    @Test func adsbFiUsesObservationTimesAndFiltersGroundStaleAndOutOfRangeAircraft() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let settings = FlightSettings(center: Coordinates(latitude: 40, longitude: 29), radius: 25)
        let response = """
        {
          "now": 1780000000000,
          "msg": "No error",
          "ac": [
            {"hex":"a00001","lat":40.1,"lon":29,"seen_pos":2,"flight":" THY123 ","alt_baro":"32000","gs":405,"track":350,"true_heading":353,"mag_heading":346},
            {"hex":"a00002","lat":40,"lon":29,"seen_pos":1,"alt_baro":"ground"},
            {"hex":"a00003","lat":40,"lon":29,"seen_pos":60,"alt_baro":30000},
            {"hex":"a00004","lat":45,"lon":60,"seen_pos":1,"alt_baro":30000},
            {"hex":"a00005","lat":40,"lon":29.2,"seen_pos":1,"alt_geom":34000,"mag_heading":"72"},
            {"hex":"a00006","lat":40,"lon":29,"seen_pos":1,"ground":true,"alt_baro":0}
          ]
        }
        """
        let result = try ADSBClient.decode(Data(response.utf8), settings: settings, receivedAt: now)
        #expect(result.map(\.id) == ["a00001", "a00005"])
        #expect(result.first?.label == "THY123")
        #expect(result.first?.altitude == 32_000)
        #expect(result.first?.observedAt == now.addingTimeInterval(-2))
        #expect(result.first?.course == 350)
        #expect(result.first?.heading == .init(degrees: 353, reference: .trueNorth))
        #expect(result.last?.altitude == 34_000)
        #expect(result.last?.course == nil)
        #expect(result.last?.heading == .init(degrees: 72, reference: .magneticNorth))
    }

    @Test func adsbFiDistinguishesAnEmptySkyFromAnInvalidResponse() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let settings = FlightSettings(center: Coordinates(latitude: 40, longitude: 29))
        let empty = Data(#"{"now":1780000000000,"ac":[]}"#.utf8)
        let wrongSchema = Data(#"{"now":1780000000000}"#.utf8)
        let badMessage = Data(#"{"now":1780000000000,"ac":[],"msg":"Unavailable"}"#.utf8)
        #expect(try ADSBClient.decode(empty, settings: settings, receivedAt: now).isEmpty)
        #expect(throws: DecodingError.self) {
            try ADSBClient.decode(wrongSchema, settings: settings, receivedAt: now)
        }
        #expect(throws: ADSBClient.Failure.self) {
            try ADSBClient.decode(badMessage, settings: settings, receivedAt: now)
        }
    }

    @Test func honorsRateLimitRetryAfter() {
        let now = Date(timeIntervalSince1970: 0)
        #expect(ADSBClient.retryDate("180", now: now) == now.addingTimeInterval(180))
        #expect(ADSBClient.retryDate("Thu, 01 Jan 1970 00:05:00 GMT", now: now) == now.addingTimeInterval(300))
    }

    @Test func trailNeverExtendsAheadOfTheAnimatedAircraft() {
        let start = Date(timeIntervalSince1970: 1_780_000_000)
        var track = AircraftTrack(observation(north: 0, course: 350, date: start), at: start)
        track.append(observation(north: 8, course: 10, date: start.addingTimeInterval(15)), at: start, duration: 4)

        let halfway = start.addingTimeInterval(2)
        #expect(track.position(at: halfway).north == 4)
        #expect(track.course(at: halfway) == 360)
        #expect(track.trail(at: halfway).map(\.north) == [0, 4])

        track.append(observation(north: 12, course: 20, date: start.addingTimeInterval(17)), at: halfway, duration: 4)
        #expect(track.trail(at: halfway).map(\.north) == [0, 4])
        let finished = halfway.addingTimeInterval(4)
        #expect(track.trail(at: finished).map(\.north) == [0, 8, 12])
    }

    @Test func samePositionTimestampRefreshesLiveMetricsWithoutAddingATrailPoint() {
        let time = Date(timeIntervalSince1970: 1_780_000_000)
        var track = AircraftTrack(observation(north: 0, course: 40, date: time, speed: 390), at: time)
        track.append(observation(north: 0, course: 40, date: time, speed: 402), at: time, duration: 15)

        #expect(track.observation.speed == 402)
        #expect(track.points.count == 1)
        #expect(!track.isMoving(at: time))
    }

    @Test func aLateFiveSecondPollKeepsTheAircraftMovingAndRetargetsWithoutJumping() {
        let time = Date(timeIntervalSince1970: 1_780_000_000)
        let duration = AircraftTrack.playbackDuration(pollInterval: 5)
        var track = AircraftTrack(observation(north: 0, course: 0, date: time), at: time)
        track.append(observation(north: 5, course: 0, date: time.addingTimeInterval(5)), at: time, duration: duration)

        let nominalUpdate = time.addingTimeInterval(5)
        let lateUpdate = time.addingTimeInterval(6.25)
        let beforeUpdate = track.position(at: lateUpdate)
        #expect(track.isMoving(at: lateUpdate))
        #expect(track.position(at: nominalUpdate).north < beforeUpdate.north)
        #expect(beforeUpdate.north < 5)

        track.append(observation(north: 10, course: 0, date: time.addingTimeInterval(10)),
                     at: lateUpdate, duration: duration)
        #expect(track.position(at: lateUpdate) == beforeUpdate)
        #expect(track.position(at: lateUpdate.addingTimeInterval(0.25)).north > beforeUpdate.north)
        #expect(track.position(at: lateUpdate.addingTimeInterval(10)).north == 10)
    }

    @Test func airlineBadgePrefersIATAAndFallsBackToICAO() throws {
        typealias Airline = RouteLookup.Route.Airline
        let decoder = JSONDecoder()
        let both = try decoder.decode(Airline.self, from: Data(#"{"name":"Test","iata":"TK","icao":"THY"}"#.utf8))
        let icao = try decoder.decode(Airline.self, from: Data(#"{"icao":"THY"}"#.utf8))
        #expect(both.code == "TK")
        #expect(icao.code == "THY")
    }

    /// Logos and tail badges are not in the repository; download them with the scripts in `scripts/`.
    private static let hasArtwork: Bool = {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Sources/Flightwall")
        return FileManager.default.fileExists(atPath: folder.appendingPathComponent("AirlineLogos/THY.png").path)
            && FileManager.default.fileExists(atPath: folder.appendingPathComponent("AirlineTails/AAL.png").path)
    }()

    @MainActor
    @Test(.enabled(if: hasArtwork)) func airlineLogoMatchesRealCallsignsAndSuppliesTheSameAccent() throws {
        let turkish = AirlineLogoCatalog.identity(airline: nil, callsign: " THY4BU ")
        #expect(turkish?.code == "TK")
        #expect(turkish?.logoKey == "THY")
        let mark = try #require(AirlineLogoCatalog.mark(for: turkish))
        #expect(mark.image.size.width > 0)
        let accent = try #require(mark.color?.usingColorSpace(.sRGB))
        #expect(accent.redComponent > accent.blueComponent)
        #expect(accent.redComponent > accent.greenComponent)
        for callsign in ["PGT123", "VF123", "SXS123", "AFR123"] {
            let identity = AirlineLogoCatalog.identity(airline: nil, callsign: callsign)
            #expect(AirlineLogoCatalog.mark(for: identity)?.image.size.width ?? 0 > 0)
        }
    }

    @MainActor
    @Test(.enabled(if: hasArtwork)) func everyIndexedAirlineHasABundledLogoAndPlainCallsignsDoNotMatch() throws {
        for callsign in ["BAW123", "KLM45", "UAL9", "DAL100", "QTR8"] {
            let identity = try #require(AirlineLogoCatalog.identity(airline: nil, callsign: callsign))
            #expect(AirlineLogoCatalog.mark(for: identity)?.image.size.width ?? 0 > 0)
        }
        #expect(AirlineLogoCatalog.identity(airline: nil, callsign: "N123AB") == nil)
        #expect(AirlineLogoCatalog.identity(airline: nil, callsign: "BAWXYZ") == nil)
    }

    @Test func unreviewedAirlineLogoUsesCodeAndDoesNotGuessFromRegistration() {
        let airline = RouteLookup.Route.Airline(name: "Other", iata: "TK", icao: "ZZZ", country_iso: nil)
        let identity = AirlineLogoCatalog.identity(airline: airline, callsign: "ZZZ12")
        #expect(identity?.code == "TK")
        #expect(identity?.logoKey == nil)
        #expect(AirlineLogoCatalog.identity(airline: nil, callsign: "THYABC") == nil)
    }

    private func observation(north: Double, course: Double, date: Date, speed: Double? = nil) -> AircraftObservation {
        AircraftObservation(
            id: "a00001", callsign: nil, registration: nil, aircraftType: nil,
            position: FlightOffset(east: 0, north: north), course: course, heading: nil,
            altitude: nil, speed: speed, observedAt: date
        )
    }

    @Test(.enabled(if: hasArtwork)) func airlinesWithATailBadgeGetOneFromTheirCallsign() {
        #expect(AirlineLogoCatalog.identity(airline: nil, callsign: "AAL100")?.tailKey == "AAL")
        #expect(AirlineLogoCatalog.identity(airline: nil, callsign: "AALXYZ") == nil)
    }
}
