import Observation
import SwiftUI

@MainActor
@Observable
final class FlightControlsState {
    struct Snapshot: Equatable {
        var status = ""
        var overlayEnabled = false
        var trailsVisible = true
        var radarOpacity = 0.33
        var planeOpacity = 1.0
        var cardOpacity = 1.0
        var markerScale = 1.0
        var mapEnabled = false
        var mapOpacity = 0.3
        var markerColor = "airline"
        var hideFromSharing = false
        var emergencyAlerts = true
        var allScreens = true
        var minAltitude = 0
        var launchAtLogin = false
        var nearby: [Row] = []
        var canRefresh = false
        var settings: FlightSettings?
        var photoContact = ""
        var profiles: [LocationProfile] = []
        var canReplay = false
        var notificationsDenied = false
        var locationDenied = false
        /// False until the setup guide is finished; the menu then offers only the guide.
        var isSetUp = true
        /// The feed in use ("adsb.fi" or "adsb.lol").
        var sourceName = "adsb.fi"
    }

    struct Row: Equatable, Identifiable {
        let id: String
        let title: String
        let route: String?
        let detail: String
        let distance: String
    }

    static let altitudeChoices = [0, 1_000, 5_000, 10_000, 20_000]

    var snapshot = Snapshot()
}

/// Everything the menu and the settings window can ask the app to do.
@MainActor
struct FlightActions {
    let setOverlayEnabled: (Bool) -> Void
    let setTrailsVisible: (Bool) -> Void
    let setRadarOpacity: (Double) -> Void
    let setPlaneOpacity: (Double) -> Void
    let setCardOpacity: (Double) -> Void
    let setMarkerScale: (Double) -> Void
    let setMapEnabled: (Bool) -> Void
    let setMapOpacity: (Double) -> Void
    let setMarkerColor: (String) -> Void
    let setHideFromSharing: (Bool) -> Void
    let setEmergencyAlerts: (Bool) -> Void
    let requestNotifications: () -> Void
    let setAllScreens: (Bool) -> Void
    let setMinAltitude: (Int) -> Void
    let setLaunchAtLogin: (Bool) -> Void
    let setPhotoContact: (String) -> Void
    let saveSettings: (FlightSettings) -> Void
    let refresh: () -> Void
    let openSettings: () -> Void
    let runWizard: () -> Void
    let finishWizard: () -> Void
    let openSource: () -> Void
    let openFlight: (String) -> Void
    let copyCard: (String) -> Void
    let startReplay: () -> Void
    let checkForUpdates: () -> Void
    let quit: () -> Void
}

struct FlightControlsView: View {
    let state: FlightControlsState
    let actions: FlightActions
    @State private var locator = LocationRequest()
    @State private var radius = 25
    @State private var picking = false
    @State private var places = PlaceSearch()
    @AppStorage("locationName") private var locationName = ""
    @AppStorage("locationNameFor") private var locationNameFor = ""

    private func nudgeRadius(_ delta: Int) {
        radius = min(max(radius + delta, FlightSettings.radii.lowerBound), FlightSettings.radii.upperBound)
        commitRadius()
    }

    private func commitRadius() {
        guard var settings = state.snapshot.settings, settings.radius != radius else { return }
        settings.radius = radius
        actions.saveSettings(settings)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Flightwall")
                    .font(.system(.headline, weight: .semibold))
                Text(state.snapshot.status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
            .accessibilityElement(children: .combine)

            Divider()

            if !state.snapshot.isSetUp {
                row(L("Kurulumu tamamla"), symbol: "checkmark.circle", action: actions.runWizard)
            } else {
                VStack(alignment: .leading, spacing: 9) {
                    Toggle(isOn: Binding(get: { state.snapshot.overlayEnabled }, set: { actions.setOverlayEnabled($0) })) {
                        Label(L("Masaüstü katmanı"), systemImage: "macwindow")
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Label(L("Yarıçap"), systemImage: "scope")
                            Spacer(minLength: 4)
                            TextField("", value: Binding(get: { radius }, set: { radius = min(max($0, FlightSettings.radii.lowerBound), FlightSettings.radii.upperBound) }), format: .number.grouping(.never))
                                .glassField()
                                .multilineTextAlignment(.trailing)
                                .frame(width: 46)
                                .onSubmit(commitRadius)
                                .onKeyPress(phases: [.down, .repeat]) { press in
                                    let step = press.modifiers.contains(.shift) ? 10 : 1
                                    switch press.key {
                                    case .upArrow: nudgeRadius(step)
                                    case .downArrow: nudgeRadius(-step)
                                    default: return .ignored
                                    }
                                    return .handled
                                }
                                .accessibilityLabel(L("Yarıçap"))
                            Text("NM").foregroundStyle(.secondary)
                            Stepper("", value: Binding(get: { radius }, set: { radius = $0; commitRadius() }), in: FlightSettings.radii, step: 5)
                                .labelsHidden()
                                .accessibilityLabel(L("Yarıçap"))
                        }
                        .monospacedDigit()
                        .disabled(state.snapshot.settings == nil)
                        Slider(value: Binding(get: { Double(radius) }, set: { radius = Int($0.rounded()) }),
                               in: Double(FlightSettings.radii.lowerBound)...Double(FlightSettings.radii.upperBound),
                               onEditingChanged: { editing in
                            // Apply when the slider is released, not on every step.
                            if !editing { commitRadius() }
                        })
                        .disabled(state.snapshot.settings == nil)
                        .accessibilityLabel(L("Yarıçap"))
                        .accessibilityValue(L("%d deniz mili", radius))
                    }
                }
                .font(.callout)
                .toggleStyle(.switch)
                .controlSize(.small)
                .padding(.horizontal, 4)

                Divider()

                VStack(spacing: 2) {
                    row(L("Şimdi güncelle"), symbol: "arrow.clockwise", action: actions.refresh)
                        .disabled(!state.snapshot.canRefresh)
                    row(locator.isFinding ? L("Konum alınıyor…") : L("Konumu yenile"), symbol: "location", action: locator.request)
                        .disabled(locator.isFinding)
                    if let message = locator.message {
                        Text(message)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                    }
                    row(L("Konum seç"), symbol: "mappin.and.ellipse") { picking.toggle(); if !picking { places.clear(); places.query = "" } }
                    if let name = currentPlaceName {
                        Label(name, systemImage: "mappin.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .padding(.horizontal, 8)
                    }
                    if picking { placePicker }
                    if state.snapshot.canReplay {
                        row(L("Son saati tekrar oynat"), symbol: "backward.end.circle", action: actions.startReplay)
                    }
                    row(L("Güncellemeleri denetle…"), symbol: "arrow.down.circle", action: actions.checkForUpdates)
                    row(L("Ayarlar…"), symbol: "gearshape", action: actions.openSettings)
                        .keyboardShortcut(",", modifiers: .command)
                }

                if !state.snapshot.nearby.isEmpty && !picking {
                    Divider()
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(state.snapshot.nearby) { row in
                            Button { actions.openFlight(row.id) } label: {
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text([row.title, row.route].compactMap { $0 }.joined(separator: "  "))
                                        .font(.callout.weight(.medium))
                                        .lineLimit(1)
                                    if !row.detail.isEmpty {
                                        Text(row.detail)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 6)
                                Text(row.distance)
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                            }
                            .buttonStyle(RowButtonStyle())
                            .help(L("%@’de aç", state.snapshot.sourceName))
                            .contextMenu {
                                Button(L("Kartı kopyala")) { actions.copyCard(row.id) }
                                Button(L("%@’de aç", state.snapshot.sourceName)) { actions.openFlight(row.id) }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.horizontal, 4)
                }

            }

            Divider()

            HStack {
                Button(state.snapshot.sourceName, systemImage: "arrow.up.right", action: actions.openSource)
                    .help(L("Veri kaynağını aç"))
                Spacer()
                Button(L("Çıkış"), systemImage: "power", action: actions.quit)
                    .keyboardShortcut("q", modifiers: .command)
            }
            .buttonStyle(RowButtonStyle())
            .font(.caption)
        }
        .padding(14)
        .frame(width: 262, alignment: .leading)
        .fixedSize(horizontal: true, vertical: true)
        .menuBackdrop()
        .onAppear {
            radius = state.snapshot.settings?.radius ?? 25
            // The popover would otherwise start with the radius field selected.
            DispatchQueue.main.async { NSApp.keyWindow?.makeFirstResponder(nil) }
        }
        .onChange(of: state.snapshot.settings?.radius) { _, value in if let value { radius = value } }
        .onChange(of: locator.coordinates) { _, coordinate in
            guard let coordinate else { return }
            actions.saveSettings(FlightSettings(center: coordinate, radius: state.snapshot.settings?.radius ?? radius))
        }
    }

    private var placePicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(L("Yer ara (şehir, adres, havalimanı)"), text: $places.query)
                    .textFieldStyle(.plain)
                    .accessibilityLabel(L("Yer ara"))
                    .onSubmit { if let first = places.results.first { choosePlace(first) } }
                if places.isSearching { ProgressView().controlSize(.mini) }
            }
            .glassField()
            .onChange(of: places.query) { _, _ in places.searchSoon() }
            ForEach(places.results) { place in
                Button { choosePlace(place) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(place.name).font(.callout).lineLimit(1)
                        if !place.detail.isEmpty { Text(place.detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowButtonStyle())
            }
            if let message = places.message { Text(message).font(.caption2).foregroundStyle(.secondary) }
            if places.query.isEmpty {
                ForEach(state.snapshot.profiles) { profile in
                    Button {
                        actions.saveSettings(FlightSettings(center: profile.center, radius: profile.radius))
                        picking = false
                    } label: {
                        Label(profile.name, systemImage: "bookmark")
                            .font(.callout)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(RowButtonStyle())
                }
            }
        }
        .padding(.horizontal, 4)
    }

    private func choosePlace(_ place: PlaceSearch.Place) {
        locationName = place.detail.isEmpty ? place.name : "\(place.name), \(place.detail)"
        locationNameFor = "\(place.coordinates.latitude),\(place.coordinates.longitude)"
        places.clear()
        places.query = ""
        picking = false
        actions.saveSettings(FlightSettings(center: place.coordinates, radius: state.snapshot.settings?.radius ?? radius))
    }

    /// The name of the chosen place, only while it still belongs to the current centre.
    private var currentPlaceName: String? {
        guard let center = state.snapshot.settings?.center,
              let name = UserDefaults.standard.string(forKey: "locationName"), !name.isEmpty,
              UserDefaults.standard.string(forKey: "locationNameFor") == "\(center.latitude),\(center.longitude)"
        else { return nil }
        return name
    }

    private func row(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(RowButtonStyle())
    }
}


/// A list row that shows it can be clicked: a soft highlight on hover, a darker one and a slight shrink while pressed.
private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        let configuration: ButtonStyle.Configuration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(configuration.isPressed ? 0.16 : hovering ? 0.08 : 0))
                )
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.12), value: hovering)
                .onHover { inside in
                    hovering = inside
                    if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                }
                .onDisappear {
                    if hovering { NSCursor.pop(); hovering = false }
                }
        }
    }
}
