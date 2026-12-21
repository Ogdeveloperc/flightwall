import SwiftUI

/// Location and radius controls shown inside the menu-bar popover.
struct LocationSection: View {
    let current: FlightSettings?
    let save: (FlightSettings) -> Void
    var addProfile: ((String, Coordinates) -> Void)?

    @State private var latitude = ""
    @State private var longitude = ""
    @State private var radius = 25
    @State private var location = LocationRequest()
    @State private var places = PlaceSearch()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TextField(L("Yer ara (şehir, adres, havalimanı)"), text: $places.query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(places.search)
                    .accessibilityLabel(L("Yer ara"))
                Button(L("Ara"), systemImage: "magnifyingglass", action: places.search)
                    .disabled(places.query.trimmingCharacters(in: .whitespaces).isEmpty || places.isSearching)
            }
            if places.isSearching { ProgressView().controlSize(.small) }
            ForEach(places.results) { place in
                HStack {
                Button {
                    latitude = place.coordinates.latitude.formatted(.number.grouping(.never).precision(.fractionLength(5)))
                    longitude = place.coordinates.longitude.formatted(.number.grouping(.never).precision(.fractionLength(5)))
                    places.clear()
                    places.query = ""
                    apply()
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
                    Button(L("Profil olarak kaydet"), systemImage: "bookmark") { addProfile(place.name, place.coordinates) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .help(L("Profil olarak kaydet"))
                }
                }
            }
            if let message = places.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                TextField(L("Enlem"), text: $latitude)
                    .accessibilityHint(L("−90 ile 90 arasında"))
                TextField(L("Boylam"), text: $longitude)
                    .accessibilityHint(L("−180 ile 180 arasında"))
            }
            .textFieldStyle(.roundedBorder)
            .onSubmit(apply)
            Stepper(L("Yarıçap: %d NM", radius), value: $radius, in: FlightSettings.radii, step: 5)
            HStack {
                Button(L("Konumumu Al"), systemImage: "location", action: location.request)
                    .disabled(location.isFinding)
                Spacer()
                Button(L("Uygula"), action: apply)
                    .buttonStyle(.borderedProminent)
                    .disabled(draft == nil || draft == current)
            }
            if location.isFinding {
                ProgressView(L("Konum alınıyor…")).controlSize(.small)
            }
            if let message = location.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
            }
        }
        .controlSize(.small)
        .onAppear(perform: load)
        .onChange(of: current) { _, _ in load() }
        .onChange(of: radius) { _, _ in
            // A radius change applies at once when the location is already valid.
            if current != nil { apply() }
        }
        .onChange(of: location.coordinates) { _, coordinate in
            guard let coordinate else { return }
            latitude = coordinate.latitude.formatted(.number.grouping(.never).precision(.fractionLength(5)))
            longitude = coordinate.longitude.formatted(.number.grouping(.never).precision(.fractionLength(5)))
            apply()
        }
    }

    private func load() {
        guard let current else { return }
        latitude = String(current.center.latitude)
        longitude = String(current.center.longitude)
        radius = current.radius
    }

    private func apply() {
        if let draft, draft != current { save(draft) }
    }

    private var draft: FlightSettings? {
        guard let latitude = decimal(latitude), let longitude = decimal(longitude) else { return nil }
        let settings = FlightSettings(center: Coordinates(latitude: latitude, longitude: longitude), radius: radius)
        return settings.isValid ? settings : nil
    }

    private func decimal(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "."))
    }
}
