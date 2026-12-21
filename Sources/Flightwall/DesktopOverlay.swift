import AppKit
import SwiftUI

@MainActor
final class DesktopOverlay {
    private struct Marker {
        let panel: NSPanel
        let view: MarkerView
    }

    private struct TrailLayer {
        let panel: NSPanel
        let view: TrailView
    }

    private let desktopIcons = Int(CGWindowLevelForKey(.desktopIconWindow))
    private var markers: [String: Marker] = [:]
    private var trailLayers: [CGDirectDisplayID: TrailLayer] = [:]
    private var detailsPanel: NSPanel?
    private var detailsView: NSHostingView<FlightDetailsView>?
    private var heldKey: String?
    private var detailsShownAt: Date?
    private(set) var heldID: String?
    var onSelection: (() -> Void)?
    var hidesFromSharing = false {
        didSet {
            guard hidesFromSharing != oldValue else { return }
            let type: NSWindow.SharingType = hidesFromSharing ? .none : .readOnly
            markers.values.forEach { $0.panel.sharingType = type }
            trailLayers.values.forEach { $0.panel.sharingType = type }
            detailsPanel?.sharingType = type
        }
    }

    private static func displayID(_ screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    /// 0 hides the radar rings; 1 is the strongest they get.
    var radarOpacity = 0.33
    var planeOpacity = 1.0
    var cardOpacity = 1.0
    var markerScale = 1.0
    var cardOptions = CardOptions()
    var cardCenter: Coordinates?
    var altitudeShadow = false
    var showAirfields = false
    private var airfieldCache: (center: Coordinates, radius: Int, items: [Airfields.Item])?
    private var pinnedID: String?
    private var pinnedUntil = Date.distantPast

    /// Show an aircraft's card for a few seconds without anyone holding its marker.
    func pin(_ id: String, seconds: TimeInterval) {
        pinnedID = id
        pinnedUntil = .now.addingTimeInterval(seconds)
    }
    var arrivalLine = false
    /// Faded Apple Maps background; off unless `mapOpacity` is above zero and a centre is set.
    var mapOpacity = 0.0
    var mapCenter: Coordinates?
    private let mapBackdrop = MapBackdrop()
    var onMapReady: (() -> Void)?
    /// White labels and trails instead of each airline's colour.
    var markerColor = "airline"
    /// Returns the photo for an aircraft if known, and starts fetching it otherwise.
    var photoFor: (String) -> PlanePhoto? = { _ in nil }

    func render(
        _ tracks: [String: AircraftTrack],
        radius: Int,
        featuredID: String?,
        showTrails: Bool,
        showRings: Bool,
        allScreens: Bool,
        routes: RouteLookup,
        now: Date
    ) {
        let screens = allScreens ? NSScreen.screens : Array(NSScreen.screens.prefix(1))
        guard !screens.isEmpty else { return }
        var liveMarkers = Set<String>()
        var liveDisplays = Set<CGDirectDisplayID>()
        for screen in screens {
            let display = Self.displayID(screen)
            liveDisplays.insert(display)
            renderScreen(
                screen, display: display, tracks: tracks, radius: radius, featuredID: featuredID,
                showTrails: showTrails, showRings: showRings, routes: routes, now: now, live: &liveMarkers
            )
        }
        if pinnedID != nil, Date.now >= pinnedUntil {
            pinnedID = nil
            if heldKey == nil { closeDetails() }
        }
        for key in Array(markers.keys) where !liveMarkers.contains(key) {
            if heldKey == key { closeDetails() }
            let marker = markers.removeValue(forKey: key)
            marker?.view.cancelPress()
            marker?.panel.orderOut(nil)
        }
        for display in Array(trailLayers.keys) where !liveDisplays.contains(display) {
            trailLayers.removeValue(forKey: display)?.panel.orderOut(nil)
        }
    }

    private func renderScreen(
        _ screen: NSScreen,
        display: CGDirectDisplayID,
        tracks: [String: AircraftTrack],
        radius: Int,
        featuredID: String?,
        showTrails: Bool,
        showRings: Bool,
        routes: RouteLookup,
        now: Date,
        live: inout Set<String>
    ) {
        let screenFrame = screen.frame
        // Fit the whole radius circle on the shorter side, so every aircraft in range is on screen.
        let scale = min(screenFrame.width, screenFrame.height) / (2 * Double(radius))
        let localBounds = NSRect(origin: .zero, size: screenFrame.size)
        func project(_ offset: FlightOffset) -> CGPoint {
            CGPoint(x: localBounds.midX + offset.east * scale, y: localBounds.midY + offset.north * scale)
        }
        func screenCourse(_ track: AircraftTrack) -> Double? {
            track.course(at: now) ?? track.observation.heading.flatMap { $0.reference == .trueNorth ? $0.degrees : nil }
        }

        let visible = tracks.filter { localBounds.insetBy(dx: -10, dy: -10).contains(project($0.value.position(at: now))) }
        let rendered = visible.map { id, track in
            let offset = track.position(at: now)
            let flight = track.observation
            let route = routes.route(for: flight.callsign, at: now)
            let airline = AirlineLogoCatalog.identity(airline: route?.airline, callsign: flight.callsign)
            let mark = AirlineLogoCatalog.mark(for: airline)
            let tail = AirlineLogoCatalog.tail(for: airline)
            return (id: id, track: track, offset: offset, position: project(offset), course: screenCourse(track),
                    flight: flight, route: route, airline: airline, color: markerColor == "white" ? NSColor.white : markerColor == "black" ? NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1) : (markerColor == "altitude" ? AltitudeColor.color(forFeet: flight.altitude) : (mark?.color ?? tail?.color ?? NSColor.white)), logo: mark?.image, tail: tail?.image)
        }

        let wantsMap = mapOpacity > 0 && mapCenter != nil
        if (showTrails && !rendered.isEmpty) || showRings || wantsMap || showAirfields {
            let view = prepareTrails(display: display, frame: screenFrame)
            view.lineOpacity = CGFloat(planeOpacity)
            view.mapOpacity = CGFloat(mapOpacity)
            if wantsMap, let mapCenter {
                view.mapImage = mapBackdrop.image(display: display, center: mapCenter, radius: radius, size: screenFrame.size) { [weak self] in self?.onMapReady?() }
            } else {
                view.mapImage = nil
            }
            view.rings = showRings ? rings(radius: radius, scale: scale, center: CGPoint(x: localBounds.midX, y: localBounds.midY)) : nil
            view.airfields = []
            if showAirfields, let cardCenter {
                if airfieldCache?.center != cardCenter || airfieldCache?.radius != radius {
                    airfieldCache = (cardCenter, radius, Airfields.near(cardCenter, radius: radius))
                }
                view.airfields = (airfieldCache?.items ?? []).map { item in
                    TrailView.Field(
                        code: item.code,
                        point: project(item.position.offset(from: cardCenter)),
                        runways: item.runways.map { (project($0.0.offset(from: cardCenter)), project($0.1.offset(from: cardCenter))) })
                }
            }
            view.arrival = nil
            if arrivalLine, let cardCenter, let held = rendered.first(where: { $0.id == heldID }),
               let destination = held.route?.destination.coordinates {
                let start = FlightDerived.coordinates(at: held.offset, from: cardCenter)
                view.arrival = FlightDerived.path(from: start, to: destination).map { project($0.offset(from: cardCenter)) }
            }
            view.lines = !showTrails ? [] : rendered.map { plane in
                TrailView.Line(
                    points: plane.track.trail(at: now).map(project),
                    aircraft: plane.position,
                    course: plane.course,
                    color: plane.color,
                    highlighted: plane.id == heldID
                )
            }
        } else {
            trailLayers[display]?.panel.orderOut(nil)
        }

        for plane in rendered {
            let key = "\(display)|\(plane.id)"
            live.insert(key)
            let anchor = CGPoint(x: screenFrame.minX + plane.position.x, y: screenFrame.minY + plane.position.y)
            let marker = marker(for: plane.id, key: key)
            marker.view.scale = CGFloat(markerScale)
            marker.view.shadowDepth = altitudeShadow ? CGFloat(min(1, (plane.flight.altitude ?? 0) / 40_000) * 12) : 0
            let layout = marker.view.update(
                label: Self.label(for: plane.flight, name: plane.route?.shownCallsign(fallback: plane.flight.label)),
                route: plane.route?.label,
                course: plane.course,
                color: plane.flight.emergencyDescription == nil ? plane.color : NSColor.systemRed,
                logo: plane.logo,
                tail: plane.tail
            )
            let frame = NSRect(origin: CGPoint(x: anchor.x - layout.iconX, y: anchor.y - layout.size.height / 2),
                               size: layout.size)
            marker.panel.alphaValue = CGFloat(planeOpacity)
            setFrame(frame, for: marker.panel)
            if heldKey == key || (pinnedID == plane.id && Date.now < pinnedUntil) {
                let distance = (plane.offset.distance * 10).rounded() / 10
                let iconFrame = NSRect(x: anchor.x - 12, y: frame.minY, width: 24, height: frame.height)
                showDetails(FlightDetailsView(flight: plane.flight, route: plane.route, airline: plane.airline, distance: distance,
                                                photo: photoFor(plane.flight.id),
                                                options: cardOptions, center: cardCenter),
                            at: iconFrame, screen: screen.visibleFrame)
            }
        }
    }

    private static func label(for flight: AircraftObservation, name: String?) -> String {
        var text = name ?? flight.label
        switch flight.trend {
        case .climbing: text += " ↑"
        case .descending: text += " ↓"
        case nil: break
        }
        return flight.emergencyDescription == nil ? text : "⚠ " + text
    }

    private func rings(radius: Int, scale: Double, center: CGPoint) -> TrailView.Rings {
        let steps = [1, 2, 5, 10, 25, 50, 100].filter { $0 < radius }.suffix(3)
        return TrailView.Rings(center: center, radii: steps.map { ($0, CGFloat(Double($0) * scale)) }, opacity: CGFloat(radarOpacity))
    }

    func clear() {
        closeDetails()
        for layer in trailLayers.values {
            layer.panel.orderOut(nil)
            layer.view.lines = []
        }
        for marker in markers.values {
            marker.view.cancelPress()
            marker.panel.orderOut(nil)
        }
        markers.removeAll()
    }

    func releaseIfMouseUp() {
        guard let heldKey, NSEvent.pressedMouseButtons & 1 == 0 else { return }
        markers[heldKey]?.view.cancelPress()
    }

    private func marker(for id: String, key: String) -> Marker {
        if let marker = markers[key] { return marker }
        let panel = makePanel(level: desktopIcons + 1, acceptsClicks: true)
        let view = MarkerView()
        view.onDetails = { [weak self] pressed in
            guard let self else { return }
            if pressed {
                self.heldID = id
                self.heldKey = key
                self.onSelection?()
            } else if self.heldKey == key {
                self.closeDetails()
                self.onSelection?()
            }
        }
        panel.contentView = view
        let marker = Marker(panel: panel, view: view)
        markers[key] = marker
        return marker
    }

    private func prepareTrails(display: CGDirectDisplayID, frame: NSRect) -> TrailView {
        if let layer = trailLayers[display] {
            setFrame(frame, for: layer.panel)
            return layer.view
        }
        let panel = makePanel(level: desktopIcons - 1, acceptsClicks: false)
        let view = TrailView(frame: NSRect(origin: .zero, size: frame.size))
        panel.contentView = view
        setFrame(frame, for: panel)
        trailLayers[display] = TrailLayer(panel: panel, view: view)
        return view
    }

    private func showDetails(_ content: FlightDetailsView, at marker: NSRect, screen: NSRect) {
        let panel = detailsPanel ?? makePanel(level: desktopIcons + 2, acceptsClicks: false)
        let size: NSSize
        if let detailsView {
            if detailsView.rootView != content {
                detailsView.rootView = content
                size = detailsView.fittingSize
            } else {
                size = panel.frame.size
            }
        } else {
            let host = NSHostingView(rootView: content)
            panel.contentView = host
            detailsView = host
            size = host.fittingSize
        }
        let x = min(screen.maxX - size.width, max(screen.minX, marker.minX))
        let above = marker.maxY + 4
        let y = above + size.height <= screen.maxY ? above : max(screen.minY, marker.minY - size.height - 4)
        let target = NSRect(origin: CGPoint(x: x, y: y), size: size)
        let appearing = !panel.isVisible
        detailsPanel = panel
        // Leave the entrance animation alone while it runs.
        if let shownAt = detailsShownAt, Date.now.timeIntervalSince(shownAt) < 0.25 { return }
        if appearing { detailsShownAt = .now }
        if appearing, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            // Rise a few points and fade in, so the card does not just blink on.
            panel.alphaValue = 0
            setFrame(target.offsetBy(dx: 0, dy: y == above ? -8 : 8), for: panel)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = CGFloat(cardOpacity)
                panel.animator().setFrame(target, display: true)
            }
        } else {
            if appearing { panel.alphaValue = CGFloat(cardOpacity) }
            setFrame(target, for: panel)
            if !appearing { panel.alphaValue = CGFloat(cardOpacity) }
        }
    }

    private func closeDetails() {
        heldID = nil
        heldKey = nil
        let panel = detailsPanel
        detailsView = nil
        detailsPanel = nil
        detailsShownAt = nil
        guard let panel else { return }
        panel.contentView = nil
        panel.orderOut(nil)
    }

    private func makePanel(level: Int, acceptsClicks: Bool) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = !acceptsClicks
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovable = false
        panel.isReleasedWhenClosed = false
        panel.isExcludedFromWindowsMenu = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.sharingType = hidesFromSharing ? .none : .readOnly
        panel.level = NSWindow.Level(rawValue: level)
        return panel
    }

    private func setFrame(_ frame: NSRect, for window: NSWindow) {
        if window.frame.size != frame.size {
            window.setFrame(frame, display: true)
        } else if window.frame.origin != frame.origin {
            window.setFrameOrigin(frame.origin)
        }
        if !window.isVisible {
            window.orderFrontRegardless()
        }
    }
}
