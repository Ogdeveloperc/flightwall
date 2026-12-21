import CoreLocation
import Observation

@MainActor
@Observable
final class LocationRequest: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waitingForAuthorization = false
    var coordinates: Coordinates?
    var message: String?
    var isFinding = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func request() {
        message = nil
        isFinding = true
        switch manager.authorizationStatus {
        case .notDetermined:
            waitingForAuthorization = true
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            manager.requestLocation()
        case .restricted, .denied:
            finish(with: L("Konum erişimi kapalı. Koordinatları elle girebilirsin."))
        @unknown default:
            finish(with: L("Konum alınamadı."))
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard waitingForAuthorization, manager.authorizationStatus != .notDetermined else { return }
        waitingForAuthorization = false
        request()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let coordinate = locations.last?.coordinate {
            coordinates = Coordinates(latitude: coordinate.latitude, longitude: coordinate.longitude)
            finish(with: nil)
        } else {
            finish(with: L("Konum alınamadı. Koordinatları elle girebilirsin."))
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(with: L("Konum alınamadı. Koordinatları elle girebilirsin."))
    }

    private func finish(with message: String?) {
        self.message = message
        isFinding = false
    }
}
