// Renders one standard tail-fin badge per airline from the Soaring Symbols package.
// usage: make-tails <soaring-symbols dist dir> <output dir>
import AppKit

let args = CommandLine.arguments
guard args.count == 3 else { print("usage: make-tails <dist> <out>"); exit(1) }
let dist = URL(fileURLWithPath: args[1]), out = URL(fileURLWithPath: args[2])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

struct Airline: Decodable {
    struct Branding: Decodable { let primary_color: String? }
    let slug: String, icao: String?, branding: Branding?
}
let airlines = try JSONDecoder().decode([Airline].self, from: Data(contentsOf: dist.appendingPathComponent("airlines.json")))

func color(_ hex: String?) -> NSColor? {
    guard var h = hex?.trimmingCharacters(in: CharacterSet(charactersIn: "#")), h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
    h = ""
    return NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
}
func luminance(_ c: NSColor) -> CGFloat { 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent }

func svgImage(_ url: URL, replacing: String? = nil) -> NSImage? {
    guard var text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
    if let replacing { text = text.replacingOccurrences(of: "currentColor", with: replacing) }
    return NSImage(data: Data(text.utf8))
}

let width = 72, height = 88
func finPath() -> NSBezierPath {
    let p = NSBezierPath()
    p.move(to: NSPoint(x: 4, y: 4))
    p.line(to: NSPoint(x: 66, y: 4))
    p.line(to: NSPoint(x: 66, y: 80))
    p.line(to: NSPoint(x: 36, y: 80))
    p.close()
    p.lineJoinStyle = .round
    return p
}

var made = 0
for airline in airlines {
    guard let icao = airline.icao?.uppercased(), icao.count == 3 else { continue }
    let base = dist.appendingPathComponent("airlines/\(airline.slug)")
    let brand = color(airline.branding?.primary_color)
    let mono = svgImage(base.appendingPathComponent("icon-mono.svg"), replacing: "#ffffff")
    let colored = svgImage(base.appendingPathComponent("icon.svg"))
    let useMono = mono != nil && brand != nil && luminance(brand!) < 0.62
    guard let icon = useMono ? mono : colored ?? mono else { continue }

    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    let fin = finPath()
    if useMono {
        brand!.setFill(); fin.fill()
    } else {
        NSColor.white.setFill(); fin.fill()
        var edge = brand ?? NSColor.darkGray
        if luminance(edge) > 0.7 { edge = edge.blended(withFraction: 0.55, of: .black) ?? .darkGray }
        edge.setStroke(); fin.lineWidth = 3; fin.stroke()
    }
    let side: CGFloat = 40
    icon.draw(in: NSRect(x: 38 - side / 2 + 4, y: 14, width: side, height: side), from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("\(icao).png"))
    made += 1
}
print("\(made) tails")
