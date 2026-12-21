import Foundation
import UserNotifications

/// Posts one macOS notification per aircraft and emergency code. Does nothing outside an app bundle.
@MainActor
final class EmergencyNotifier: NSObject, UNUserNotificationCenterDelegate {
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleURL.pathExtension == "app" ? UNUserNotificationCenter.current() : nil
    }

    private var announced = Set<String>()

    func requestPermission(then done: (@Sendable () -> Void)? = nil) {
        guard let center else { return }
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in done?() }
    }

    /// Asks for permission only when the user has not been asked yet.
    func requestPermissionIfUndetermined() async {
        guard let center else { return }
        if await center.notificationSettings().authorizationStatus == .notDetermined { requestPermission() }
    }

    /// True when macOS has refused notifications for this app (outside an app bundle: false).
    func isDenied() async -> Bool {
        guard let center else { return false }
        return await center.notificationSettings().authorizationStatus == .denied
    }

    private var watched: [String: Date] = [:]

    func post(title: String, body: String, id: String) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    /// One notification per matching aircraft, then quiet for `cooldown` seconds. Returns true when it fired.
    @discardableResult
    func announceWatch(_ flight: AircraftObservation, rule: WatchRule, distance: Double, cooldown: TimeInterval, now: Date = .now) -> Bool {
        guard let center else { return false }
        if let last = watched[flight.id], now.timeIntervalSince(last) < cooldown { return false }
        watched[flight.id] = now
        let content = UNMutableNotificationContent()
        content.title = [flight.label, flight.aircraftType].compactMap { $0 }.joined(separator: " · ")
        content.body = L("%@ NM uzakta", distance.formatted(.number.precision(.fractionLength(1))))
        content.sound = .default
        center.add(UNNotificationRequest(identifier: "watch|\(flight.id)|\(now.timeIntervalSince1970)", content: content, trigger: nil))
        return true
    }

    @discardableResult
    func announce(_ flight: AircraftObservation, distance: Double) -> Bool {
        guard let center, let reason = flight.emergencyDescription else { return false }
        let key = "\(flight.id)|\(flight.squawk ?? flight.emergency ?? "")"
        guard announced.insert(key).inserted else { return false }
        let content = UNMutableNotificationContent()
        content.title = "\(flight.label) · \(reason)"
        content.body = L("%@ NM uzakta", distance.formatted(.number.precision(.fractionLength(1))))
        content.sound = .default
        center.add(UNNotificationRequest(identifier: key, content: content, trigger: nil))
        return true
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
