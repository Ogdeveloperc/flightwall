import AppKit
import MapKit

/// Fetches one faded Apple Maps image per display, drawn to the same scale as the radar.
@MainActor
final class MapBackdrop {
    private struct Entry {
        var key = ""
        var image: NSImage?
        var pending = false
        var failedAt = Date.distantPast
    }

    private var entries: [CGDirectDisplayID: Entry] = [:]

    /// Returns the image for this display if it is ready, and starts fetching it otherwise.
    func image(display: CGDirectDisplayID, center: Coordinates, radius: Int, size: CGSize, onReady: @escaping () -> Void) -> NSImage? {
        let key = "\(center.latitude),\(center.longitude),\(radius),\(Int(size.width))x\(Int(size.height))"
        var entry = entries[display] ?? Entry()
        if entry.key == key, entry.image != nil || entry.pending || Date.now.timeIntervalSince(entry.failedAt) < 60 {
            return entry.key == key ? entry.image : nil
        }
        if entry.key != key { entry.image = nil }
        entry.key = key
        entry.pending = true
        entries[display] = entry

        // The radar plane is metres per point; the map's own units depend on latitude.
        let scale = min(size.width, size.height) / (2 * Double(radius))
        let widthMetres = Double(size.width) / scale * 1852
        let heightMetres = Double(size.height) / scale * 1852
        let middle = MKMapPoint(CLLocationCoordinate2D(latitude: center.latitude, longitude: center.longitude))
        let perMetre = MKMapPointsPerMeterAtLatitude(center.latitude)
        let rect = MKMapRect(x: middle.x - widthMetres * perMetre / 2, y: middle.y - heightMetres * perMetre / 2,
                             width: widthMetres * perMetre, height: heightMetres * perMetre)

        let options = MKMapSnapshotter.Options()
        options.mapRect = rect
        options.size = CGSize(width: max(200, size.width / 2), height: max(200, size.height / 2))
        // Satellite imagery carries no place names, so no district labels end up on the desktop.
        options.mapType = .satellite
        options.showsBuildings = false
        options.appearance = NSAppearance(named: .darkAqua)
        MKMapSnapshotter(options: options).start { [weak self] snapshot, _ in
            MainActor.assumeIsolated {
                guard let self, var entry = self.entries[display], entry.key == key else { return }
                entry.pending = false
                if let snapshot {
                    entry.image = snapshot.image
                } else {
                    entry.failedAt = .now
                }
                self.entries[display] = entry
                onReady()
            }
        }
        return entry.image
    }
}
