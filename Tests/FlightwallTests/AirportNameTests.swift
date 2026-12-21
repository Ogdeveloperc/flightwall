import Testing
@testable import Flightwall

struct AirportNameTests {
    @Test func genericWordsAreRemovedInManyLanguages() {
        #expect(AirportName.short("John F Kennedy International Airport") == "John F Kennedy")
        #expect(AirportName.short("Frankfurt am Main Airport") == "Frankfurt am Main")
        #expect(AirportName.short("İstanbul Havalimanı") == "İstanbul")
        #expect(AirportName.short("Aeroporto Internazionale di Roma Fiumicino") == "Roma Fiumicino")
        #expect(AirportName.short("Aeropuerto Internacional de Málaga") == "Málaga")
        #expect(AirportName.short("Flughafen München") == "München")
        #expect(AirportName.short("成田国際空港") == "成田")
        #expect(AirportName.short("Sabiha Gökçen Uluslararası Havalimanı") == "Sabiha Gökçen")
        #expect(AirportName.short("Airport") == "Airport")
        #expect(AirportName.short(nil) == nil)
    }
}

struct AirfieldTests {
    @Test func bundledAirfieldsLoadAndFilterByRadius() throws {
        #expect(Airfields.all.count > 3000)
        let istanbul = Coordinates(latitude: 41.26, longitude: 28.74)
        let near = Airfields.near(istanbul, radius: 40)
        #expect(near.contains { $0.code == "IST" && !$0.runways.isEmpty })
        #expect(near.contains { $0.code == "SAW" })
        #expect(!near.contains { $0.code == "ESB" })
    }
}
