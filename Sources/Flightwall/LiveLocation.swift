import CoreLocation

/// Follows the Mac's position while the user has switched "live location" on. It reports a new
/// position only after a real move (about 2 km), so the aircraft request is not redone for jitter.
@MainActor
final class LiveLocation: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var running = false
    var onMove: ((Coordinates) -> Void)?
    var onAuthorizationChange: (() -> Void)?

    /// True when macOS has refused the location permission.
    var isDenied: Bool { manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.distanceFilter = 2_000
    }

    func set(enabled: Bool) {
        guard enabled != running else { return }
        running = enabled
        guard enabled else { manager.stopUpdatingLocation(); return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: manager.startUpdatingLocation()
        default: break
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        onAuthorizationChange?()
        guard running else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: manager.startUpdatingLocation()
        default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard running, let coordinate = locations.last?.coordinate else { return }
        onMove?(Coordinates(latitude: coordinate.latitude, longitude: coordinate.longitude))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
