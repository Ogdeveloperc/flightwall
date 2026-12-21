import SwiftUI

struct FlightDetailsView: View, Equatable {
    let flight: AircraftObservation
    let route: RouteLookup.Route?
    let airline: AirlineLogoCatalog.Identity?
    let distance: Double
    var photo: PlanePhoto? = nil
    var options = CardOptions()
    /// The user's position, needed to place the aircraft and work out the time to go.
    var center: Coordinates? = nil
    /// Draw on an opaque background; used when the card is saved as a picture.
    var solid = false

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.flight == rhs.flight && lhs.route == rhs.route && lhs.airline == rhs.airline && lhs.distance == rhs.distance && lhs.photo == rhs.photo
            && lhs.options == rhs.options && lhs.center == rhs.center && lhs.solid == rhs.solid
    }

    var body: some View {
        if reduceTransparency || solid {
            content
                .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 16))
                .padding(5)
        } else if #available(macOS 26, *) {
            content
                .glassEffect(.regular, in: .rect(cornerRadius: 16))
                .padding(5)
        } else {
            content
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                .padding(5)
        }
    }

    private var tint: Color {
        AirlineLogoCatalog.mark(for: airline)?.color.map(Color.init(nsColor:)) ?? .secondary
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let emergency = flight.emergencyDescription {
                Label(emergency, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6)
                    .background(Color.red)
            }
            if let photo {
                PlanePhotoView(photo: photo)
                    .padding([.top, .horizontal], 8)
            }
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    identity
                    routeBlock
                    statusLine
                }
                keyMetrics
                extraMetrics
                footer
            }
            .padding(14)
        }
        .frame(width: 292, alignment: .leading)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenSummary)
    }

    private var identity: some View {
        HStack(alignment: .center, spacing: 10) {
            if let airline { airlineBadge(airline) }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(route?.shownCallsign(fallback: flight.label) ?? flight.label)
                        .font(.system(.title3, weight: .semibold))
                        .lineLimit(1)
                    if options.flag, let flag = route?.airline?.flag {
                        Text(flag).font(.system(.title3, weight: .semibold))
                    }
                    Spacer(minLength: 0)
                }
                if let name = airline?.name {
                    Text(name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let type = [flight.aircraftType, flight.registration].compactMap({ $0 }).joined(separator: " · ").nilIfEmpty {
                    HStack(spacing: 5) {
                        Text(type)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if options.badges { specialBadges }
                    }
                }
                if options.operatorName, airline?.name == nil, let owner = flight.operatorName?.capitalized {
                    Text(owner)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder private var routeBlock: some View {
        if let route, let origin = route.origin.code, let destination = route.destination.code {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(origin).font(.system(.title2, weight: .bold))
                    ZStack {
                        Rectangle().fill(tint.opacity(0.4)).frame(height: 1)
                        Image(systemName: "airplane")
                            .font(.caption)
                            .foregroundStyle(tint)
                            .padding(.horizontal, 3)
                    }
                    Text(destination).font(.system(.title2, weight: .bold))
                }
                .fixedSize(horizontal: false, vertical: true)
                if route.origin.shortName != nil || route.destination.shortName != nil {
                    HStack(alignment: .top, spacing: 12) {
                        Text(route.origin.shortName ?? "")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .multilineTextAlignment(.leading)
                        Text(route.destination.shortName ?? "")
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .multilineTextAlignment(.trailing)
                    }
                    .font(.caption2.weight(.regular))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                }
            }
        }
    }

    @ViewBuilder private var specialBadges: some View {
        if flight.isMilitary { badge(L("Askeri")) }
        if flight.isHelicopter { badge(L("Helikopter")) }
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(.primary.opacity(0.12), in: Capsule())
    }

    /// Flight phase and the straight-line time to go, when they can be known.
    @ViewBuilder private var statusLine: some View {
        let phase = options.phase ? FlightDerived.phase(altitude: flight.altitude, verticalRate: flight.verticalRate) : nil
        let eta = options.eta ? timeToGo : nil
        if phase != nil || eta != nil {
            HStack(spacing: 6) {
                if let phase { Text(phase.title) }
                if phase != nil, eta != nil { Text("·").foregroundStyle(.tertiary) }
                if let eta { Text(L("Varışa %@", FlightDerived.durationText(minutes: eta))) }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }

    private var timeToGo: Int? {
        guard let center, let destination = route?.destination.coordinates else { return nil }
        let here = FlightDerived.coordinates(at: flight.position, from: center)
        return FlightDerived.minutesToGo(remaining: FlightDerived.distance(from: here, to: destination), speed: flight.speed)
    }

    private var extras: [(label: String, value: String)] {
        var items: [(String, String)] = []
        if options.mach, let mach = flight.mach { items.append(("Mach", String(format: "%.2f", mach))) }
        if options.indicatedSpeed, let ias = flight.indicatedSpeed { items.append(("IAS", whole(ias) + " kt")) }
        if options.targetAltitude, let target = flight.targetAltitude { items.append((A("Hedef", "SEL"), whole(target) + " ft")) }
        if options.wind, let speed = flight.windSpeed, let direction = flight.windDirection {
            items.append((A("Rüzgâr", "WIND"), degrees(direction) + " / " + whole(speed) + " kt"))
        }
        if options.squawk, let squawk = flight.squawk { items.append((A("Squawk", "SQK"), squawk)) }
        if options.temperature, let temperature = flight.outsideTemperature { items.append((A("Dış sıc.", "OAT"), whole(temperature) + " °C")) }
        return items
    }

    @ViewBuilder private var extraMetrics: some View {
        let items = extras
        if !items.isEmpty {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: min(3, items.count)),
                      alignment: .leading, spacing: 8) {
                ForEach(items.indices, id: \.self) { index in
                    VStack(spacing: 1) {
                        Text(items[index].label).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                        Text(items[index].value).font(.system(.footnote, weight: .regular)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private var metrics: [(label: String, value: String, unit: String)] {
        var items: [(String, String, String)] = []
        if let altitude = flight.altitude { items.append((A("İrtifa", "ALT"), whole(altitude), "ft")) }
        if let speed = flight.speed { items.append((A("Hız", "GS"), whole(speed), "kt")) }
        if let vertical = verticalText { items.append((A("Dikey", "V/S"), vertical, A("ft/dk", "ft/min"))) }
        if let heading = flight.heading {
            items.append((A("Yön", "HDG"), degrees(heading.degrees), heading.reference == .trueNorth ? A("gerçek", "T") : A("manyetik", "M")))
        } else if let course = flight.course {
            items.append((A("Gidiş", "TRK"), degrees(course), ""))
        }
        return items
    }

    /// Only the figures that are known; nothing is shown for missing data.
    @ViewBuilder private var keyMetrics: some View {
        let items = metrics
        if !items.isEmpty {
            let columns = Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: items.count == 4 ? 2 : items.count)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                ForEach(items.indices, id: \.self) { index in
                    keyMetric(items[index].label, items[index].value, items[index].unit)
                }
            }
        }
    }

    private var verticalText: String? {
        guard let rate = flight.verticalRate else { return nil }
        guard abs(rate) >= 100 else { return "0" }
        return (rate > 0 ? "↑" : "↓") + whole(abs(rate))
    }

    private var footer: some View {
        TimelineView(.periodic(from: flight.observedAt, by: 1)) { context in
            let age = max(0, Int(context.date.timeIntervalSince(flight.observedAt)))
            HStack(spacing: 8) {
                Text(L("Konumuna %@ NM", distance.formatted(.number.precision(.fractionLength(1)))))
                Spacer(minLength: 0)
                Text(L("%d sn önce", age)).foregroundStyle(.tertiary)
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
    }

    private func keyMetric(_ label: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .center, spacing: 1) {
            Text(label).font(.caption.weight(.bold))
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value).font(.system(.title3, weight: .regular)).monospacedDigit()
                Text(unit).font(.caption2).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    private func airlineBadge(_ airline: AirlineLogoCatalog.Identity) -> some View {
        Group {
            if let tail = AirlineLogoCatalog.tail(for: airline) {
                Image(nsImage: tail.image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 34, height: 42)
            } else if let logo = AirlineLogoCatalog.mark(for: airline) {
                Image(nsImage: logo.image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 56, height: 18)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 3)
                    .background(.white.opacity(0.94), in: RoundedRectangle(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.primary.opacity(0.08)))
            } else {
                Text(airline.code)
                    .font(.system(.caption2, weight: .semibold))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: 4))
            }
        }
    }

    private var spokenSummary: String {
        var parts = [route?.shownCallsign(fallback: flight.label) ?? flight.label]
        if let name = airline?.name { parts.append(name) }
        if let origin = route?.origin.code, let destination = route?.destination.code {
            parts.append(L("%@ kalkışlı, %@ varışlı olağan rota", origin, destination))
        }
        if let altitude = flight.altitude { parts.append(L("%@ fit", whole(altitude))) }
        if let speed = flight.speed { parts.append(L("%@ knot", whole(speed))) }
        switch flight.trend {
        case .climbing: parts.append(L("tırmanıyor"))
        case .descending: parts.append(L("alçalıyor"))
        case nil: break
        }
        if let emergency = flight.emergencyDescription { parts.insert(emergency, at: 0) }
        return parts.joined(separator: ", ")
    }

    private func whole(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }

    private func degrees(_ value: Double) -> String {
        String(format: "%03d°", Int(value.rounded()) % 360)
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
