import Testing
@testable import Flightwall

struct RoutePlausibilityTests {
    private func route(_ from: (Double, Double), _ to: (Double, Double)) -> RouteLookup.Route {
        RouteLookup.Route(
            callsign_iata: nil, airline: nil,
            origin: .init(iata_code: "A", icao_code: nil, latitude: from.0, longitude: from.1),
            destination: .init(iata_code: "B", icao_code: nil, latitude: to.0, longitude: to.1))
    }

    private let izmir = Coordinates(latitude: 38.8, longitude: 26.97)

    @Test func staleRoutesFarFromTheAircraftAreRejected() {
        // Seen live: Transavia TVF45QT listed as Orly → Vienna while flying over İzmir.
        #expect(!route((48.7233, 2.3794), (48.1103, 16.5697)).fits(position: izmir))
        // Austrian AUA95 listed as Vienna → Cancún over İzmir.
        #expect(!route((48.1103, 16.5697), (21.0365, -86.8771)).fits(position: izmir))
    }

    @Test func realRoutesWithAirwayDetoursAreKept() {
        // Kraków → Antalya passes the Aegean about 160 NM off the straight line.
        #expect(route((50.0777, 19.7848), (36.8987, 30.8005)).fits(position: izmir))
        // Malta → İstanbul and İzmir → Sabiha Gökçen near İzmir.
        #expect(route((35.8575, 14.4775), (41.2613, 28.7419)).fits(position: izmir))
        #expect(route((38.2924, 27.1570), (40.8986, 29.3092)).fits(position: izmir))
    }

    @Test func missingAirportCoordinatesKeepTheRoute() {
        let route = RouteLookup.Route(callsign_iata: nil, airline: nil,
                                      origin: .init(iata_code: "A", icao_code: nil), destination: .init(iata_code: "B", icao_code: nil))
        #expect(route.fits(position: izmir))
    }

    @Test func offsetsTurnBackIntoCoordinates() {
        let moved = izmir.moved(by: FlightOffset(east: 30, north: -20))
        let back = moved.offset(from: izmir)
        #expect(abs(back.east - 30) < 0.5)
        #expect(abs(back.north + 20) < 0.5)
    }
}
