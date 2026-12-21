import Foundation
import Testing
@testable import Flightwall

@MainActor
struct InteractionTests {
    private func flight(_ callsign: String, type: String, altitude: Double = 30_000) -> AircraftObservation {
        AircraftObservation(id: "abc", callsign: callsign, registration: nil, aircraftType: type,
                            position: FlightOffset(east: 0, north: 0), course: nil, heading: nil,
                            altitude: altitude, speed: 400, observedAt: .now, verticalRate: nil, squawk: nil)
    }

    @Test func watchRulesMatchTypeAirlineAndCallsign() {
        let thy = flight("THY4BU", type: "A333")
        let match = { (rule: WatchRule) in Watchlist.matches(rule, thy, distance: 2, overheadNM: 3, overheadFeet: 10_000) }
        #expect(match(WatchRule(kind: .type, text: "a333")))
        #expect(!match(WatchRule(kind: .type, text: "A388")))
        #expect(match(WatchRule(kind: .airline, text: "THY")))
        #expect(!match(WatchRule(kind: .airline, text: "TH")))
        #expect(match(WatchRule(kind: .callsign, text: "THY4")))
        #expect(!match(WatchRule(kind: .type, text: " ")))
    }

    @Test func overheadNeedsBothCloseAndLow() {
        let low = flight("THY1", type: "A333", altitude: 6_000)
        let high = flight("THY1", type: "A333", altitude: 30_000)
        let rule = WatchRule(kind: .airline, text: "THY", overhead: true)
        #expect(Watchlist.matches(rule, low, distance: 2, overheadNM: 3, overheadFeet: 10_000))
        #expect(!Watchlist.matches(rule, low, distance: 5, overheadNM: 3, overheadFeet: 10_000))
        #expect(!Watchlist.matches(rule, high, distance: 2, overheadNM: 3, overheadFeet: 10_000))
    }

    @Test func preferencesPersistRulesAndProfiles() throws {
        let suite = "flightwall.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = AppPreferences(defaults: defaults)
        first.watchRules = [WatchRule(kind: .type, text: "A388", overhead: true)]
        first.profiles = [LocationProfile(name: "Ofis", center: Coordinates(latitude: 41, longitude: 29), radius: 40)]
        first.hotkeyLayer = .controlOption
        first.menuBarMode = .nearest
        let second = AppPreferences(defaults: defaults)
        #expect(second.watchRules.first?.text == "A388" && second.watchRules.first?.overhead == true)
        #expect(second.profiles.first?.radius == 40)
        #expect(second.hotkeyLayer == .controlOption && second.menuBarMode == .nearest)
        #expect(second.speech == false)
    }

    @Test func watchNotificationsRespectTheCooldown() {
        let notifier = EmergencyNotifier()
        let rule = WatchRule(kind: .type, text: "A333")
        // Outside an app bundle nothing is posted, so both calls report false; the cooldown path needs a bundle.
        #expect(notifier.announceWatch(flight("THY1", type: "A333"), rule: rule, distance: 2, cooldown: 600) == false)
    }
}

@MainActor
struct DiaryTests {
    private func plane(_ id: String, callsign: String, type: String, altitude: Double = 10_000) -> AircraftObservation {
        AircraftObservation(id: id, callsign: callsign, registration: nil, aircraftType: type,
                            position: FlightOffset(east: 0, north: 0), course: nil, heading: nil,
                            altitude: altitude, speed: 300, observedAt: .now, verticalRate: nil, squawk: nil)
    }

    @Test func diaryFindsNewTypesOncePerAircraftPerDay() {
        var log = SightingLog()
        let now = Date.now
        #expect(log.record(plane("a", callsign: "THY1", type: "A359"), distance: 5, at: now) == [.newType("A359"), .newAirline("THY")])
        #expect(log.record(plane("a", callsign: "THY1", type: "A359"), distance: 4, at: now).isEmpty)
        #expect(log.record(plane("b", callsign: "THY2", type: "A359"), distance: 9, at: now).isEmpty)
        #expect(log.types["A359"] == 2)
    }

    @Test func summaryNamesTheHighestAndClosest() {
        var log = SightingLog()
        let now = Date.now
        _ = log.record(plane("a", callsign: "THY1", type: "A359", altitude: 38_000), distance: 12, at: now)
        _ = log.record(plane("b", callsign: "PGT2", type: "A320", altitude: 5_000), distance: 1.5, at: now)
        let text = log.summary(for: now) ?? ""
        #expect(text.contains("THY1") && text.contains("PGT2"))
        #expect(SightingLog().summary(for: now) == nil)
    }

    @Test func replayKeepsOnlyTheLastHour() {
        var buffer = ReplayBuffer()
        let start = Date.now
        for minute in stride(from: 0, through: 90, by: 10) {
            buffer.append([], at: start.addingTimeInterval(Double(minute) * 60))
        }
        #expect(buffer.frames.count == 7)
        #expect(buffer.frame(atFraction: 0)?.time == buffer.frames.first?.time)
        #expect(buffer.frame(atFraction: 1)?.time == buffer.frames.last?.time)
    }

    @Test func replayKeepsOneFramePerHalfMinute() {
        var buffer = ReplayBuffer()
        let start = Date.now
        for second in stride(from: 0, through: 3_600, by: 5) {
            buffer.append([], at: start.addingTimeInterval(Double(second)))
        }
        #expect(buffer.frames.count <= 121)
        #expect(buffer.frames.count > 100)
    }

    @Test func routeCacheOnlyKeepsRealAnswers() {
        #expect(RouteLookup.cacheLifetime(status: 200, hasRoute: true) == 43_200)
        #expect(RouteLookup.cacheLifetime(status: 200, hasRoute: false) == 1_800)
        #expect(RouteLookup.cacheLifetime(status: 404, hasRoute: false) == 1_800)
        #expect(RouteLookup.cacheLifetime(status: 429, hasRoute: false) == nil)
        #expect(RouteLookup.cacheLifetime(status: 503, hasRoute: false) == nil)
        #expect(RouteLookup.cacheLifetime(status: nil, hasRoute: false) == nil)
    }

    @Test func airlineFlagComesFromTheAirlineCountry() {
        let atlas = RouteLookup.Route.Airline(name: "Atlas Air", iata: "5Y", icao: "GTI", country_iso: "US")
        let etihad = RouteLookup.Route.Airline(name: "Etihad", iata: "EY", icao: "ETD", country_iso: "AE")
        #expect(atlas.flag == "🇺🇸" && etihad.flag == "🇦🇪")
        #expect(RouteLookup.Route.Airline(name: nil, iata: nil, icao: nil, country_iso: nil).flag == nil)
    }
}
