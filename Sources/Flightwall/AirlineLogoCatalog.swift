import AppKit

enum AirlineLogoCatalog {
    struct Identity: Equatable, Sendable {
        let code: String
        let name: String?
        let logoKey: String?
        var tailKey: String? = nil
    }

    struct Mark {
        let image: NSImage
        let color: NSColor?
    }

    /// A standard tail-fin badge (same shape for every airline) with the airline symbol on it.
    struct Tail {
        let image: NSImage
        let color: NSColor?
    }

    private struct Entry: Sendable {
        let iata: String?
        let icao: String
        let name: String?
        let matchesIATACallsign: Bool
    }

    private struct IndexRecord: Decodable {
        let icao: String
        let iata: String?
    }

    private static let entries: [Entry] = {
        let curated = [
            Entry(iata: "TK", icao: "THY", name: "Turkish Airlines", matchesIATACallsign: true),
            Entry(iata: "PC", icao: "PGT", name: "Pegasus Airlines", matchesIATACallsign: true),
            Entry(iata: "VF", icao: "TKJ", name: "AJet", matchesIATACallsign: true),
            Entry(iata: "XQ", icao: "SXS", name: "SunExpress", matchesIATACallsign: true),
            Entry(iata: "AF", icao: "AFR", name: "Air France", matchesIATACallsign: true),
        ]
        let known = Set(curated.map(\.icao))
        guard let url = Bundle.module.url(forResource: "commons", withExtension: "json", subdirectory: "AirlineLogos"),
              let data = try? Data(contentsOf: url),
              let records = try? JSONDecoder().decode([IndexRecord].self, from: data) else { return curated }
        let indexed = records.filter { !known.contains($0.icao) }
            .map { Entry(iata: $0.iata, icao: $0.icao, name: nil, matchesIATACallsign: false) }
        return curated + indexed
    }()

    private static let byICAO = Dictionary(entries.map { ($0.icao, $0) }, uniquingKeysWith: { first, _ in first })
    private static let byIATA = Dictionary(
        entries.compactMap { entry in entry.iata.map { ($0, entry) } },
        uniquingKeysWith: { first, _ in first }
    )
    private static let legacyIATA = Dictionary(
        entries.filter(\.matchesIATACallsign).compactMap { entry in entry.iata.map { ($0, entry) } },
        uniquingKeysWith: { first, _ in first }
    )
    private static let logoKeys: Set<String> = Set(entries.map(\.icao).filter { resourceURL($0) != nil })

    private static let tailKeys: Set<String> = Set(
        (Bundle.module.urls(forResourcesWithExtension: "png", subdirectory: "AirlineTails") ?? []).map { $0.deletingPathExtension().lastPathComponent }
    )

    static func identity(airline: RouteLookup.Route.Airline?, callsign: String?) -> Identity? {
        if let airline, let code = airline.code {
            let icao = airline.icao?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let entry: Entry?
            if let icao, !icao.isEmpty {
                entry = byICAO[icao]
            } else {
                entry = byIATA[code.uppercased()]
            }
            let tail = [icao, entry?.icao].lazy.compactMap { $0 }.first { tailKeys.contains($0) }
            return Identity(code: code, name: airline.name ?? entry?.name, logoKey: entry.flatMap { hasLogo($0.icao) ? $0.icao : nil }, tailKey: tail)
        }
        guard let callsign = callsign?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() else { return nil }
        func followedByDigit(_ length: Int) -> Bool {
            guard let digit = callsign.dropFirst(length).utf8.first else { return false }
            return (48...57).contains(digit)
        }
        let entry = (followedByDigit(3) ? byICAO[String(callsign.prefix(3))] : nil)
            ?? (followedByDigit(2) ? legacyIATA[String(callsign.prefix(2))] : nil)
        if let entry, hasLogo(entry.icao) || tailKeys.contains(entry.icao) {
            return Identity(code: entry.iata ?? entry.icao, name: entry.name, logoKey: hasLogo(entry.icao) ? entry.icao : nil,
                            tailKey: tailKeys.contains(entry.icao) ? entry.icao : nil)
        }
        let prefix = String(callsign.prefix(3))
        if entry == nil, followedByDigit(3), tailKeys.contains(prefix) {
            return Identity(code: prefix, name: nil, logoKey: nil, tailKey: prefix)
        }
        return nil
    }

    @MainActor
    private static var tailCache: [String: Tail?] = [:]

    @MainActor
    static func tail(for identity: Identity?) -> Tail? {
        guard let identity else { return nil }
        guard let key = identity.tailKey else { return composedTail(for: identity) }
        if let cached = tailCache[key] { return cached }
        var tail: Tail?
        if let url = Bundle.module.url(forResource: key, withExtension: "png", subdirectory: "AirlineTails"),
           let data = try? Data(contentsOf: url), let bitmap = NSBitmapImageRep(data: data) {
            let image = NSImage(size: NSSize(width: bitmap.pixelsWide / 2, height: bitmap.pixelsHigh / 2))
            image.addRepresentation(bitmap)
            tail = Tail(image: image, color: accent(from: bitmap))
        }
        tailCache[key] = .some(tail)
        return tail
    }

    private static func resourceURL(_ key: String) -> URL? {
        ["png", "jpg"].lazy.compactMap {
            Bundle.module.url(forResource: key, withExtension: $0, subdirectory: "AirlineLogos")
        }.first
    }

    private static func hasLogo(_ key: String) -> Bool { logoKeys.contains(key) }

    @MainActor
    private static var cache: [String: Mark?] = [:]

    @MainActor
    static func mark(for identity: Identity?) -> Mark? {
        guard let key = identity?.logoKey else { return nil }
        if let cached = cache[key] { return cached }
        var mark: Mark?
        if let url = resourceURL(key), let data = try? Data(contentsOf: url), let bitmap = NSBitmapImageRep(data: data) {
            let image = NSImage(size: bitmap.size)
            image.addRepresentation(bitmap)
            mark = Mark(image: image, color: accent(from: bitmap))
        }
        cache[key] = .some(mark)
        return mark
    }

    /// Airlines with a logo but no ready-made badge get the same tail-fin shape in their colour, with the logo on a white label.
    @MainActor
    private static func composedTail(for identity: Identity) -> Tail? {
        guard identity.logoKey != nil, let key = identity.logoKey else { return nil }
        let cacheKey = "composed:" + key
        if let cached = tailCache[cacheKey] { return cached }
        var result: Tail?
        if let mark = mark(for: identity) {
            let width = 72, height = 88
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            let fin = NSBezierPath()
            fin.move(to: NSPoint(x: 4, y: 4))
            fin.line(to: NSPoint(x: 66, y: 4))
            fin.line(to: NSPoint(x: 66, y: 80))
            fin.line(to: NSPoint(x: 36, y: 80))
            fin.close()
            fin.lineJoinStyle = .round
            // The fin takes the logo's own background colour; transparent logos sit on white.
            let background = backgroundColor(of: mark.image) ?? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
            background.setFill()
            fin.fill()
            fin.addClip()
            if background.brightnessComponent > 0.85 {
                (mark.color ?? NSColor.darkGray).setStroke()
                fin.lineWidth = 8
                fin.stroke()
            }
            let box = NSRect(x: 25, y: 9, width: 37, height: 38)
            // Crop the logo's empty margins first so the symbol itself fills the fin.
            var source = contentRect(of: mark.image, background: background)
            // For wordmark logos with a symbol on the left, use just the symbol so it fills the fin.
            if let symbol = leadingSymbol(of: mark.image, content: source, background: background) { source = symbol }
            let fit = min(box.width / source.width, box.height / source.height)
            let target = NSRect(x: box.midX - source.width * fit / 2, y: box.midY - source.height * fit / 2,
                                width: source.width * fit, height: source.height * fit)
            mark.image.draw(in: target, from: source, operation: .sourceOver, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()
            let image = NSImage(size: NSSize(width: width / 2, height: height / 2))
            image.addRepresentation(bitmap)
            result = Tail(image: image, color: mark.color)
        }
        tailCache[cacheKey] = .some(result)
        return result
    }

    /// For a wide wordmark with a compact symbol on its left (separated by a blank gap), returns the symbol's rectangle.
    @MainActor
    private static func leadingSymbol(of image: NSImage, content: NSRect, background: NSColor) -> NSRect? {
        guard content.width > content.height * 1.8,
              let bitmap = image.representations.compactMap({ $0 as? NSBitmapImageRep }).first,
              let reference = background.usingColorSpace(.sRGB) else { return nil }
        let scaleX = CGFloat(bitmap.pixelsWide) / image.size.width, scaleY = CGFloat(bitmap.pixelsHigh) / image.size.height
        let fromX = Int(content.minX * scaleX), toX = min(bitmap.pixelsWide, Int(content.maxX * scaleX))
        let fromY = bitmap.pixelsHigh - Int(content.maxY * scaleY), toY = min(bitmap.pixelsHigh, bitmap.pixelsHigh - Int(content.minY * scaleY))
        guard fromX < toX, fromY < toY else { return nil }
        func occupied(_ x: Int) -> Bool {
            for y in stride(from: max(0, fromY), to: toY, by: 1) {
                guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), pixel.alphaComponent >= 0.2 else { continue }
                let difference = abs(pixel.redComponent - reference.redComponent) + abs(pixel.greenComponent - reference.greenComponent)
                    + abs(pixel.blueComponent - reference.blueComponent)
                if difference > 0.25 { return true }
            }
            return false
        }
        var x = fromX
        while x < toX, !occupied(x) { x += 1 }
        let start = x
        while x < toX, occupied(x) { x += 1 }
        let end = x
        var gap = 0
        while x < toX, !occupied(x) { x += 1; gap += 1 }
        let width = CGFloat(end - start) / scaleX
        // A symbol is compact (not much wider than tall), is followed by a real gap and then more artwork.
        guard x < toX, gap >= max(2, (end - start) / 12), width <= content.height * 1.35, width >= content.height * 0.5 else { return nil }
        return NSRect(x: CGFloat(start) / scaleX, y: content.minY, width: width, height: content.height)
    }

    /// Bounding box (in image points) of everything that differs from the background.
    @MainActor
    private static func contentRect(of image: NSImage, background: NSColor) -> NSRect {
        let full = NSRect(origin: .zero, size: image.size)
        guard let bitmap = image.representations.compactMap({ $0 as? NSBitmapImageRep }).first,
              let reference = background.usingColorSpace(.sRGB) else { return full }
        var minX = bitmap.pixelsWide, maxX = -1, minY = bitmap.pixelsHigh, maxY = -1
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                let difference = pixel.alphaComponent < 0.2 ? 0
                    : abs(pixel.redComponent - reference.redComponent) + abs(pixel.greenComponent - reference.greenComponent)
                        + abs(pixel.blueComponent - reference.blueComponent)
                if difference > 0.25 { minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y) }
            }
        }
        guard maxX >= minX, maxY >= minY else { return full }
        let scaleX = image.size.width / CGFloat(bitmap.pixelsWide), scaleY = image.size.height / CGFloat(bitmap.pixelsHigh)
        // Bitmap rows count from the top; image coordinates from the bottom.
        return NSRect(x: CGFloat(minX) * scaleX, y: CGFloat(bitmap.pixelsHigh - 1 - maxY) * scaleY,
                      width: CGFloat(maxX - minX + 1) * scaleX, height: CGFloat(maxY - minY + 1) * scaleY)
    }

    @MainActor
    private static func backgroundColor(of image: NSImage) -> NSColor? {
        guard let bitmap = image.representations.compactMap({ $0 as? NSBitmapImageRep }).first else { return nil }
        let corners = [(0, 0), (bitmap.pixelsWide - 1, 0), (0, bitmap.pixelsHigh - 1), (bitmap.pixelsWide - 1, bitmap.pixelsHigh - 1)]
        let colors = corners.compactMap { bitmap.colorAt(x: $0.0, y: $0.1)?.usingColorSpace(.sRGB) }
        guard colors.count == 4, colors.allSatisfy({ $0.alphaComponent > 0.9 }) else { return nil }
        let r = colors.map(\.redComponent).reduce(0, +) / 4
        let g = colors.map(\.greenComponent).reduce(0, +) / 4
        let b = colors.map(\.blueComponent).reduce(0, +) / 4
        return NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
    }

    private struct HueSample {
        var weight: CGFloat = 0
        var bestSampleWeight: CGFloat = 0
        var color: NSColor?
    }

    @MainActor
    static func accent(from bitmap: NSBitmapImageRep) -> NSColor? {
        var hues = Array(repeating: HueSample(), count: 24)
        let step = max(1, max(bitmap.pixelsWide, bitmap.pixelsHigh) / 48)
        for y in stride(from: 0, to: bitmap.pixelsHigh, by: step) {
            for x in stride(from: 0, to: bitmap.pixelsWide, by: step) {
                guard let pixel = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      pixel.alphaComponent >= 0.5, pixel.saturationComponent >= 0.24,
                      pixel.brightnessComponent >= 0.18 else { continue }
                let index = Int((pixel.hueComponent * CGFloat(hues.count)).rounded()) % hues.count
                let weight = pixel.alphaComponent * pixel.saturationComponent
                hues[index].weight += weight
                let vibrance = weight * pixel.brightnessComponent
                if vibrance > hues[index].bestSampleWeight {
                    hues[index].bestSampleWeight = vibrance
                    hues[index].color = pixel
                }
            }
        }
        guard let color = hues.max(by: { $0.weight < $1.weight })?.color else { return nil }
        return NSColor(
            hue: color.hueComponent,
            saturation: color.saturationComponent,
            brightness: max(0.7, color.brightnessComponent),
            alpha: 1
        )
    }
}
