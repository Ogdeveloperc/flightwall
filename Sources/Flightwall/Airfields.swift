import Foundation

/// Large and medium airports with their runways, from OurAirports (public domain), bundled with the app.
enum Airfields {
    struct Item: Sendable {
        let code: String
        let position: Coordinates
        let runways: [(Coordinates, Coordinates)]
    }

    private struct Raw: Decodable {
        let c: String
        let la: Double
        let lo: Double
        let r: [[Double]]
    }

    static let all: [Item] = {
        guard let url = Bundle.module.url(forResource: "airfields", withExtension: "json", subdirectory: "Airfields"),
              let data = try? Data(contentsOf: url),
              let raw = try? JSONDecoder().decode([Raw].self, from: data) else { return [] }
        return raw.map { item in
            Item(code: item.c, position: Coordinates(latitude: item.la, longitude: item.lo),
                 runways: item.r.compactMap { $0.count == 4 ? (Coordinates(latitude: $0[0], longitude: $0[1]), Coordinates(latitude: $0[2], longitude: $0[3])) : nil })
        }
    }()

    /// Airports inside the radius, with a small margin so runways at the edge still show.
    static func near(_ center: Coordinates, radius: Int, in items: [Item] = all) -> [Item] {
        items.filter { $0.position.offset(from: center).distance <= Double(radius) + 3 }
    }
}
