import Foundation
import Observation

/// Which of the extra rows the detail card shows. Every row also needs its data to exist.
struct CardOptions: Equatable, Sendable {
    var flag = true
    var badges = true
    var operatorName = true
    var phase = true
    var eta = true
    var mach = true
    var indicatedSpeed = true
    var targetAltitude = true
    var wind = true
    var temperature = true
    var squawk = true
}

/// Settings added after the first release. Views bind to these directly; every change is saved at once
/// and `onChange` lets the controller redraw the desktop.
@MainActor
@Observable
final class AppPreferences {
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored var onChange: (() -> Void)?

    var card: CardOptions { didSet { save(card, "cardOptions2") } }
    /// A soft shadow under each aircraft that moves away as it climbs.
    var altitudeShadow: Bool { didSet { save(altitudeShadow, "altitudeShadow") } }
    /// Fade the aircraft after sunset at the user's location.
    var nightDim: Bool { didSet { save(nightDim, "nightDim") } }
    var nightAmount: Double { didSet { save(nightAmount, "nightAmount") } }
    /// A dashed line from the held aircraft to its destination.
    var airfields: Bool { didSet { save(airfields, "airfields") } }
    var arrivalLine: Bool { didSet { save(arrivalLine, "arrivalLine") } }
    var menuBarMode: MenuBarMode { didSet { save(menuBarMode.rawValue, "menuBarMode") } }
    var hotkeyLayer: HotkeyChoice { didSet { save(hotkeyLayer.rawValue, "hotkeyLayer") } }
    var hotkeyCard: HotkeyChoice { didSet { save(hotkeyCard.rawValue, "hotkeyCard") } }
    var watchRules: [WatchRule] { didSet { save(watchRules, "watchRules") } }
    /// "Overhead" means closer than this many NM and lower than this many feet.
    var overheadNM: Double { didSet { save(overheadNM, "overheadNM") } }
    var overheadFeet: Double { didSet { save(overheadFeet, "overheadFeet") } }
    var watchCooldownMinutes: Double { didSet { save(watchCooldownMinutes, "watchCooldownMinutes") } }
    var dataSource: ADSBClient.Source { didSet { save(dataSource.rawValue, "dataSource") } }
    var speech: Bool { didSet { save(speech, "speech") } }
    var sightingLog: Bool { didSet { save(sightingLog, "sightingLog") } }
    var dailySummary: Bool { didSet { save(dailySummary, "dailySummary") } }
    var summaryHour: Double { didSet { save(summaryHour, "summaryHour") } }
    var replay: Bool { didSet { save(replay, "replay") } }
    /// Follow the Mac's position and move the aircraft area with it. Off by default.
    var liveLocation: Bool { didSet { save(liveLocation, "liveLocation") } }
    var profiles: [LocationProfile] { didSet { save(profiles, "locationProfiles") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        card = defaults.string(forKey: "cardOptions2").flatMap { Self.decode(CardOptions.self, $0) } ?? CardOptions()
        altitudeShadow = defaults.object(forKey: "altitudeShadow") as? Bool ?? false
        nightDim = defaults.object(forKey: "nightDim") as? Bool ?? false
        nightAmount = min(max(defaults.object(forKey: "nightAmount") as? Double ?? 0.5, 0.1), 0.8)
        airfields = defaults.object(forKey: "airfields") as? Bool ?? false
        arrivalLine = defaults.object(forKey: "arrivalLine") as? Bool ?? true
        menuBarMode = defaults.string(forKey: "menuBarMode").flatMap(MenuBarMode.init) ?? .count
        hotkeyLayer = defaults.string(forKey: "hotkeyLayer").flatMap(HotkeyChoice.init) ?? .off
        hotkeyCard = defaults.string(forKey: "hotkeyCard").flatMap(HotkeyChoice.init) ?? .off
        watchRules = defaults.string(forKey: "watchRules").flatMap { Self.decode([WatchRule].self, $0) } ?? []
        overheadNM = min(max(defaults.object(forKey: "overheadNM") as? Double ?? 3, 1), 20)
        overheadFeet = min(max(defaults.object(forKey: "overheadFeet") as? Double ?? 10_000, 1_000), 40_000)
        watchCooldownMinutes = min(max(defaults.object(forKey: "watchCooldownMinutes") as? Double ?? 60, 5), 720)
        dataSource = defaults.string(forKey: "dataSource").flatMap(ADSBClient.Source.init) ?? .auto
        speech = defaults.object(forKey: "speech") as? Bool ?? false
        sightingLog = defaults.object(forKey: "sightingLog") as? Bool ?? true
        dailySummary = defaults.object(forKey: "dailySummary") as? Bool ?? false
        summaryHour = min(max(defaults.object(forKey: "summaryHour") as? Double ?? 21, 0), 23)
        replay = defaults.object(forKey: "replay") as? Bool ?? true
        liveLocation = defaults.object(forKey: "liveLocation") as? Bool ?? false
        profiles = defaults.string(forKey: "locationProfiles").flatMap { Self.decode([LocationProfile].self, $0) } ?? []
    }

    private func save(_ value: String, _ key: String) {
        defaults.set(value, forKey: key)
        onChange?()
    }

    private func save(_ value: Bool, _ key: String) {
        defaults.set(value, forKey: key)
        onChange?()
    }

    private func save(_ value: Double, _ key: String) {
        defaults.set(value, forKey: key)
        onChange?()
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value), let text = String(data: data, encoding: .utf8) {
            defaults.set(text, forKey: key)
        }
        onChange?()
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ text: String) -> T? {
        try? JSONDecoder().decode(type, from: Data(text.utf8))
    }
}

extension CardOptions: Codable {}
