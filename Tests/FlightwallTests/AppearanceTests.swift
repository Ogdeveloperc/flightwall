import Foundation
import Testing
@testable import Flightwall

struct AppearanceTests {
    @Test func sunIsHighAtNoonAndBelowTheHorizonAtMidnight() {
        let noon = Date(timeIntervalSince1970: 1_782_036_120) // 2026-06-21 10:02 UTC, solar noon at 29°E
        let high = Sun.elevation(latitude: 41, longitude: 29, at: noon)
        #expect(abs(high - 72.4) < 3)
        let midnight = noon.addingTimeInterval(12 * 3600)
        #expect(Sun.elevation(latitude: 41, longitude: 29, at: midnight) < -20)
        #expect(Sun.nightFactor(latitude: 41, longitude: 29, at: midnight) == 1)
        #expect(Sun.nightFactor(latitude: 41, longitude: 29, at: noon) == 0)
    }

    @Test func altitudeColourMovesFromWarmToCool() {
        let low = AltitudeColor.color(forFeet: 0).hueComponent
        let high = AltitudeColor.color(forFeet: 40_000).hueComponent
        #expect(low < 0.12 && high > 0.7)
    }

    @Test func greatCirclePathKeepsBothEnds() {
        let a = Coordinates(latitude: 41.26, longitude: 28.74), b = Coordinates(latitude: 40.64, longitude: -73.78)
        let path = FlightDerived.path(from: a, to: b)
        #expect(path.count == 49)
        #expect(abs(path[0].latitude - a.latitude) < 0.01 && abs(path[48].longitude - b.longitude) < 0.01)
        #expect(path[24].latitude > 50)
    }
}
