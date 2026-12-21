import Foundation
import Testing
@testable import Flightwall

struct FlightDerivedTests {
    @Test func phaseFollowsAltitudeAndVerticalRate() {
        #expect(FlightDerived.phase(altitude: 2_000, verticalRate: 1_800) == .departure)
        #expect(FlightDerived.phase(altitude: 15_000, verticalRate: 2_000) == .climbing)
        #expect(FlightDerived.phase(altitude: 36_000, verticalRate: 0) == .cruise)
        #expect(FlightDerived.phase(altitude: 20_000, verticalRate: -1_800) == .descending)
        #expect(FlightDerived.phase(altitude: 2_500, verticalRate: -700) == .approach)
        #expect(FlightDerived.phase(altitude: 5_000, verticalRate: 0) == nil)
        #expect(FlightDerived.phase(altitude: nil, verticalRate: -2_000) == nil)
    }

    @Test func greatCircleDistanceAndInverseProjectionAgree() {
        let istanbul = Coordinates(latitude: 41.2613, longitude: 28.7419)
        let newYork = Coordinates(latitude: 40.6398, longitude: -73.7789)
        let distance = FlightDerived.distance(from: istanbul, to: newYork)
        #expect(abs(distance - 4_336) < 40)

        let center = Coordinates(latitude: 40, longitude: 29)
        let point = Coordinates(latitude: 41.3, longitude: 31.2)
        let back = FlightDerived.coordinates(at: point.offset(from: center), from: center)
        #expect(abs(back.latitude - point.latitude) < 0.001)
        #expect(abs(back.longitude - point.longitude) < 0.001)
    }

    @Test func timeToGoIsOnlyGivenWhenItMakesSense() {
        #expect(FlightDerived.minutesToGo(remaining: 480, speed: 480) == 60)
        #expect(FlightDerived.minutesToGo(remaining: 480, speed: nil) == nil)
        #expect(FlightDerived.minutesToGo(remaining: 480, speed: 60) == nil)
        #expect(FlightDerived.minutesToGo(remaining: 30_000, speed: 480) == nil)
    }

    @Test func flagComesFromTheAddressBlock() {
        #expect(FlightDerived.flag(forHex: "4bb2a1") == "🇹🇷")
        #expect(FlightDerived.flag(forHex: "a1b2c3") == "🇺🇸")
        #expect(FlightDerived.flag(forHex: "3c6444") == "🇩🇪")
        #expect(FlightDerived.flag(forHex: "ffffff") == nil)
        #expect(FlightDerived.flag(forHex: "~abc") == nil)
    }

    @Test func cardOptionsSurviveARoundTrip() throws {
        var options = CardOptions()
        options.mach = false
        let data = try JSONEncoder().encode(options)
        #expect(try JSONDecoder().decode(CardOptions.self, from: data) == options)
    }
}
