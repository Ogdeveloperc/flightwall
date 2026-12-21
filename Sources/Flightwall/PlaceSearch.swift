import MapKit
import Observation

/// Looks a place up by name (city, address, airport) with Apple's map search. The text typed goes to Apple.
@MainActor
@Observable
final class PlaceSearch {
    struct Place: Identifiable, Equatable {
        let id = UUID()
        let name: String
        let detail: String
        let coordinates: Coordinates
    }

    var query = ""
    private(set) var results: [Place] = []
    private(set) var isSearching = false
    private(set) var message: String?
    private var task: Task<Void, Never>?

    func search() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        task?.cancel()
        message = nil
        guard !text.isEmpty else { results = []; return }
        isSearching = true
        task = Task {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = text
            do {
                let response = try await MKLocalSearch(request: request).start()
                guard !Task.isCancelled else { return }
                results = response.mapItems.prefix(5).compactMap { item in
                    let point = item.placemark.coordinate
                    let coordinates = Coordinates(latitude: point.latitude, longitude: point.longitude)
                    guard coordinates.isValid else { return nil }
                    let detail = [item.placemark.locality, item.placemark.administrativeArea, item.placemark.country]
                        .compactMap { $0 }.joined(separator: ", ")
                    return Place(name: item.name ?? text, detail: detail, coordinates: coordinates)
                }
                if results.isEmpty { message = L("Sonuç bulunamadı.") }
            } catch {
                guard !Task.isCancelled else { return }
                results = []
                message = L("Arama yapılamadı. İnternet bağlantını kontrol et.")
            }
            isSearching = false
        }
    }

    /// Searches shortly after the last keystroke, so results follow the typing.
    func searchSoon() {
        debounce?.cancel()
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else { clear(); return }
        debounce = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            search()
        }
    }

    private var debounce: Task<Void, Never>?

    func clear() {
        debounce?.cancel()
        task?.cancel()
        results = []
        message = nil
        isSearching = false
    }
}
