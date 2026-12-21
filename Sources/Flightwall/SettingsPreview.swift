import AppKit
import SwiftUI

/// A sample aircraft and detail card that follow the appearance settings, so they can be judged with no traffic overhead.
struct SettingsPreview: View {
    let snapshot: FlightControlsState.Snapshot
    var shadow = false

    fileprivate static let flight = AircraftObservation(
        id: "4bb2a1", callsign: "THY4BU", registration: "TC-JNA", aircraftType: "A333",
        position: FlightOffset(east: 0, north: 0), course: 70, heading: .init(degrees: 248, reference: .magneticNorth),
        altitude: 34000, speed: 462, observedAt: .now, verticalRate: -1200, squawk: "2431",
        mach: 0.79, indicatedSpeed: 280, targetAltitude: 33000, windDirection: 228, windSpeed: 40, outsideTemperature: -52,
        operatorName: "TURK HAVA YOLLARI")
    fileprivate static let route = RouteLookup.Route(
        callsign_iata: "TK1", airline: nil,
        origin: .init(iata_code: "IST", icao_code: nil, name: "İstanbul Airport", latitude: 41.2613, longitude: 28.7419),
        destination: .init(iata_code: "JFK", icao_code: nil, name: "John F Kennedy International Airport", latitude: 40.6398, longitude: -73.7789))
    fileprivate static let airline = AirlineLogoCatalog.identity(airline: nil, callsign: "THY4BU")
    fileprivate static let center = Coordinates(latitude: 47, longitude: -30)

    private var color: NSColor {
        switch snapshot.markerColor {
        case "white": return .white
        case "black": return NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        case "altitude": return AltitudeColor.color(forFeet: Self.flight.altitude)
        default:
            let tail = AirlineLogoCatalog.tail(for: Self.airline)
            return AirlineLogoCatalog.mark(for: Self.airline)?.color ?? tail?.color ?? .white
        }
    }

    /// A stand-in for the wallpaper with the radar rings and, when on, a sketch of the map.
    private var backdrop: some View {
        Canvas { context, size in
            if snapshot.mapEnabled {
                let ink = Color.white.opacity(snapshot.mapOpacity * 0.5)
                var roads = Path()
                roads.move(to: CGPoint(x: 0, y: size.height * 0.72)); roads.addCurve(to: CGPoint(x: size.width, y: size.height * 0.3), control1: CGPoint(x: size.width * 0.35, y: size.height * 0.5), control2: CGPoint(x: size.width * 0.6, y: size.height * 0.9))
                roads.move(to: CGPoint(x: size.width * 0.2, y: 0)); roads.addLine(to: CGPoint(x: size.width * 0.45, y: size.height))
                roads.move(to: CGPoint(x: size.width * 0.7, y: 0)); roads.addLine(to: CGPoint(x: size.width * 0.9, y: size.height))
                roads.move(to: CGPoint(x: 0, y: size.height * 0.25)); roads.addLine(to: CGPoint(x: size.width, y: size.height * 0.5))
                context.stroke(roads, with: .color(ink), lineWidth: 1)
                context.fill(Path(roundedRect: CGRect(x: size.width * 0.05, y: size.height * 0.05, width: size.width * 0.12, height: size.height * 0.3), cornerRadius: 4), with: .color(Color.white.opacity(snapshot.mapOpacity * 0.35)))
            }
            let center = CGPoint(x: size.width * 0.28, y: size.height * 0.62)
            context.fill(Path(ellipseIn: CGRect(x: center.x - 2.5, y: center.y - 2.5, width: 5, height: 5)), with: .color(.white.opacity(0.55 * snapshot.radarOpacity)))
            for (index, radius) in [48.0, 96.0, 144.0].enumerated() {
                context.stroke(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                               with: .color(.white.opacity(0.15 * snapshot.radarOpacity)), lineWidth: 1)
                context.draw(Text("\((index + 1) * 10) NM").font(.system(size: 9, weight: .medium)).foregroundColor(.white.opacity(0.48 * snapshot.radarOpacity)),
                             at: CGPoint(x: center.x + 18, y: center.y - radius - 6))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    var body: some View {
        let cardScale = 0.58
        HStack(spacing: 16) {
            PreviewMarker(scale: snapshot.markerScale, color: color, shadow: shadow)
                .opacity(snapshot.planeOpacity)
                .frame(maxWidth: .infinity)
            FlightDetailsView(flight: Self.flight, route: Self.route, airline: Self.airline, distance: 106.3)
                .fixedSize()
                .scaleEffect(cardScale)
                .opacity(snapshot.cardOpacity)
                .frame(width: 292 * cardScale, height: 300 * cardScale)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(backdrop)
        .background(
            LinearGradient(colors: [Color(red: 0.10, green: 0.16, blue: 0.27), Color(red: 0.20, green: 0.13, blue: 0.24)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .accessibilityHidden(true)
    }
}

/// The detail card with sample data, so the rows can be switched on and off and judged at once.
struct CardPreview: View {
    let options: CardOptions
    let opacity: Double

    var body: some View {
        FlightDetailsView(flight: SettingsPreview.flight, route: SettingsPreview.route, airline: SettingsPreview.airline,
                          distance: 106.3, options: options, center: SettingsPreview.center)
            .fixedSize()
            .scaleEffect(0.62)
            .opacity(opacity)
            .frame(width: 292 * 0.62, height: 330 * 0.62)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                LinearGradient(colors: [Color(red: 0.10, green: 0.16, blue: 0.27), Color(red: 0.20, green: 0.13, blue: 0.24)], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .accessibilityHidden(true)
    }
}

private struct PreviewMarker: NSViewRepresentable {
    let scale: Double
    let color: NSColor
    var shadow = false

    func makeNSView(context: Context) -> MarkerView { MarkerView() }

    func updateNSView(_ view: MarkerView, context: Context) {
        view.scale = CGFloat(scale)
        view.shadowDepth = shadow ? 9 : 0
        let airline = AirlineLogoCatalog.identity(airline: nil, callsign: "THY4BU")
        let tail = AirlineLogoCatalog.tail(for: airline)
        let layout = view.update(label: "THY4BU", route: "IST → JFK", course: 70, color: color, logo: nil, tail: tail?.image)
        view.setFrameSize(layout.size)
        view.invalidateIntrinsicContentSize()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: MarkerView, context: Context) -> CGSize? {
        nsView.update(label: "THY4BU", route: "IST → JFK", course: 70, color: color, logo: nil, tail: AirlineLogoCatalog.tail(for: AirlineLogoCatalog.identity(airline: nil, callsign: "THY4BU"))?.image).size
    }
}
