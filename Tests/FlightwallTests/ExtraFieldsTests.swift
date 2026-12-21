import Foundation
import Testing
@testable import Flightwall

struct ExtraFieldsTests {
    @Test func decodesTheExtraAdsbFieldsAndLeavesMissingOnesNil() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        let settings = FlightSettings(center: Coordinates(latitude: 40, longitude: 29), radius: 25)
        let response = """
        {"now":1780000000000,"ac":[
          {"hex":"a00001","lat":40.1,"lon":29,"seen_pos":1,"alt_baro":30000,"mach":0.78,"ias":280,"nav_altitude_mcp":35008,
           "wd":228,"ws":40,"oat":-17,"category":"A3","dbFlags":1,"ownOp":"QANTAS AIRWAYS LIMITED","year":"2011"},
          {"hex":"a00002","lat":40.1,"lon":29.1,"seen_pos":1,"alt_baro":3000}
        ]}
        """
        let result = try ADSBClient.decode(Data(response.utf8), settings: settings, receivedAt: now)
        let full = try #require(result.first { $0.id == "a00001" })
        #expect(full.mach == 0.78)
        #expect(full.indicatedSpeed == 280)
        #expect(full.targetAltitude == 35_008)
        #expect(full.windDirection == 228 && full.windSpeed == 40)
        #expect(full.outsideTemperature == -17)
        #expect(full.category == "A3" && full.isMilitary && !full.isHelicopter)
        #expect(full.operatorName == "QANTAS AIRWAYS LIMITED")
        #expect(full.buildYear == 2011)
        let bare = try #require(result.first { $0.id == "a00002" })
        #expect(bare.mach == nil && bare.targetAltitude == nil && bare.windSpeed == nil && bare.operatorName == nil)
    }

    @Test func routeAirportsCarryCoordinates() throws {
        let json = Data(#"{"iata_code":"IST","icao_code":"LTFM","name":"İstanbul Airport","latitude":41.2613,"longitude":28.74195}"#.utf8)
        let airport = try JSONDecoder().decode(RouteLookup.Route.Airport.self, from: json)
        #expect(airport.coordinates == Coordinates(latitude: 41.2613, longitude: 28.74195))
        let bare = try JSONDecoder().decode(RouteLookup.Route.Airport.self, from: Data(#"{"iata_code":"IST"}"#.utf8))
        #expect(bare.coordinates == nil)
    }
}
