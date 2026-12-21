import SwiftUI

/// Location and radius controls shown in the setup wizard and the settings window.
struct LocationSection: View {
    let current: FlightSettings?
    let save: (FlightSettings) -> Void
    var addProfile: ((String, Coordinates) -> Void)?
    /// In the setup guide the place name goes here instead of the saved preferences.
    var draft: WizardDraft?

    @State private var latitude = ""
    @State private var longitude = ""
    @State private var radius = 25
    @State private var location = LocationRequest()
    @State private var places = PlaceSearch()
    @FocusState private var coordinateFocus: Bool
    @AppStorage("locationName") private var locationName = ""
    @AppStorage("locationNameFor") private var locationNameFor = ""

    private func key(_ c: Coordinates) -> String { "\(c.latitude),\(c.longitude)" }

    /// The chosen place's name, only while it still belongs to the current centre.
    private var shownName: String? {
        guard let current else { return nil }
        let name = draft?.placeName ?? locationName
        let nameFor = draft?.placeNameFor ?? locationNameFor
        return !name.isEmpty && nameFor == key(current.center) ? name : nil
    }

    private func remember(_ name: String, for key: String) {
        if let draft {
            draft.placeName = name
            draft.placeNameFor = key
        } else {
            locationName = name
            locationNameFor = key
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(L("Yer ara (şehir, adres, havalimanı)"), text: $places.query)
                    .textFieldStyle(.plain)
                    .accessibilityLabel(L("Yer ara"))
                    .onSubmit { if let first = places.results.first { choose(first) } }
                if places.isSearching { ProgressView().controlSize(.mini) }
            }
            .glassField()
            .onChange(of: places.query) { _, _ in places.searchSoon() }

            ForEach(places.results) { place in
                HStack {
                    Button {
                        choose(place)
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(place.name).lineLimit(1)
                            if !place.detail.isEmpty {
                                Text(place.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if let addProfile {
                        Button { addProfile(place.name, place.coordinates) } label: { Image(systemName: "bookmark") }
                            .buttonStyle(.borderless)
                            .help(L("Profil olarak kaydet"))
                            .accessibilityLabel(L("Profil olarak kaydet"))
                    }
                }
            }
            if let message = places.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
            if let shownName {
                Label(L("Seçili yer: %@", shownName), systemImage: "mappin.circle.fill")
                    .font(.callout)
            }

            HStack(spacing: 6) {
                TextField(L("Enlem"), text: $latitude).glassField().focused($coordinateFocus)
                    .accessibilityHint(L("−90 ile 90 arasında"))
                TextField(L("Boylam"), text: $longitude).glassField().focused($coordinateFocus)
                    .accessibilityHint(L("−180 ile 180 arasında"))
            }
            .onSubmit { applyTyped() }
            .onChange(of: coordinateFocus) { _, focused in if !focused { applyTyped() } }
            // Typed coordinates apply by themselves once both fields make a valid place and typing pauses.
            .task(id: "\(latitude)|\(longitude)") {
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
                applyTyped()
            }
            Stepper(L("Yarıçap: %d NM", radius), value: $radius, in: FlightSettings.radii, step: 5)
            Button(L("Konumumu Al"), systemImage: "location", action: location.request)
                .disabled(location.isFinding)
            if location.isFinding {
                ProgressView(L("Konum alınıyor…")).controlSize(.small)
            }
            if let message = location.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
        }
        .onAppear(perform: load)
        .onChange(of: current) { _, _ in load() }
        .onChange(of: radius) { _, value in
            // A radius change applies at once when the location is already valid.
            if let current, value != current.radius { save(FlightSettings(center: current.center, radius: value)) }
        }
        .onChange(of: location.coordinates) { _, coordinate in
            guard let coordinate else { return }
            remember("", for: "")
            set(coordinate)
            applyTyped()
        }
    }

    private func choose(_ place: PlaceSearch.Place) {
        remember(place.detail.isEmpty ? place.name : "\(place.name), \(place.detail)", for: key(place.coordinates))
        set(place.coordinates)
        places.clear()
        places.query = ""
        save(FlightSettings(center: place.coordinates, radius: radius))
    }

    private func set(_ coordinate: Coordinates) {
        latitude = coordinate.latitude.formatted(.number.grouping(.never).precision(.fractionLength(5)))
        longitude = coordinate.longitude.formatted(.number.grouping(.never).precision(.fractionLength(5)))
    }

    private func load() {
        guard let current else { return }
        set(current.center)
        radius = current.radius
    }

    /// Applies hand-typed coordinates; a changed position drops the remembered place name.
    private func applyTyped() {
        guard let typed, differs(typed) else { return }
        save(typed)
    }

    /// Rounded text (5 decimals) is about a metre off, which is not a new place.
    private func differs(_ settings: FlightSettings) -> Bool {
        guard let current else { return true }
        return settings.radius != current.radius
            || abs(settings.center.latitude - current.center.latitude) > 1e-5
            || abs(settings.center.longitude - current.center.longitude) > 1e-5
    }

    private var typed: FlightSettings? {
        guard let latitude = decimal(latitude), let longitude = decimal(longitude) else { return nil }
        let settings = FlightSettings(center: Coordinates(latitude: latitude, longitude: longitude), radius: radius)
        return settings.isValid ? settings : nil
    }

    private func decimal(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "."))
    }
}

/// One button look for every setup and settings control: same height, same corners, one accent for the main action.
struct GlassButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: 30)
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(prominent ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.primary.opacity(0.1)))
            )
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(prominent ? 0 : 0.2)))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
    }
}

extension ButtonStyle where Self == GlassButtonStyle {
    static var glass: GlassButtonStyle { GlassButtonStyle() }
    static var glassProminent: GlassButtonStyle { GlassButtonStyle(prominent: true) }
}
