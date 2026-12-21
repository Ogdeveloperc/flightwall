import AppKit

@MainActor
final class TrailView: NSView {
    struct Line {
        let points: [CGPoint]
        let aircraft: CGPoint
        let course: Double?
        let color: NSColor
        let highlighted: Bool
    }

    struct Rings {
        let center: CGPoint
        let radii: [(nauticalMiles: Int, points: CGFloat)]
        var opacity: CGFloat = 0.33
    }

    struct Field {
        let code: String
        let point: CGPoint
        let runways: [(CGPoint, CGPoint)]
    }

    var airfields: [Field] = [] { didSet { needsDisplay = true } }

    /// Dashed great-circle line from the held aircraft to its destination.
    var arrival: [CGPoint]? { didSet { needsDisplay = true } }
    var lines: [Line] = [] { didSet { needsDisplay = true } }
    var rings: Rings? { didSet { needsDisplay = true } }
    var lineOpacity: CGFloat = 1 { didSet { needsDisplay = true } }
    var mapImage: NSImage? { didSet { needsDisplay = true } }
    var mapOpacity: CGFloat = 0 { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        if let mapImage, mapOpacity > 0 {
            mapImage.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: mapOpacity)
        }
        if let rings {
            context.saveGState()
            context.setLineWidth(0.5)
            context.setStrokeColor(CGColor(gray: 1, alpha: 0.15 * rings.opacity))
            context.setFillColor(CGColor(gray: 1, alpha: 0.55 * rings.opacity))
            context.fillEllipse(in: CGRect(x: rings.center.x - 2.5, y: rings.center.y - 2.5, width: 5, height: 5))
            for ring in rings.radii {
                context.strokeEllipse(in: CGRect(x: rings.center.x - ring.points, y: rings.center.y - ring.points,
                                                 width: ring.points * 2, height: ring.points * 2))
                let text = "\(ring.nauticalMiles) NM" as NSString
                text.draw(at: NSPoint(x: rings.center.x + 4, y: rings.center.y + ring.points + 2), withAttributes: [
                    .font: NSFont.systemFont(ofSize: 9, weight: .medium),
                    .foregroundColor: NSColor.white.withAlphaComponent(0.48 * rings.opacity),
                ])
            }
            context.restoreGState()
        }
        if !airfields.isEmpty {
            context.saveGState()
            context.setLineCap(.round)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 9, weight: .medium),
                .foregroundColor: NSColor.white.withAlphaComponent(0.5 * lineOpacity),
            ]
            for field in airfields {
                context.setStrokeColor(CGColor(gray: 1, alpha: 0.4 * lineOpacity))
                context.setLineWidth(1.5)
                for runway in field.runways {
                    context.move(to: runway.0)
                    context.addLine(to: runway.1)
                }
                context.strokePath()
                (field.code as NSString).draw(at: NSPoint(x: field.point.x + 6, y: field.point.y + 4), withAttributes: attributes)
            }
            context.restoreGState()
        }
        if let arrival, arrival.count > 1 {
            context.saveGState()
            context.setStrokeColor(CGColor(gray: 1, alpha: 0.5 * lineOpacity))
            context.setLineWidth(1.2)
            context.setLineDash(phase: 0, lengths: [5, 5])
            context.setShadow(offset: CGSize(width: 0, height: -1), blur: 1, color: CGColor(gray: 0, alpha: 0.35))
            context.addLines(between: arrival)
            context.strokePath()
            context.restoreGState()
        }
        context.saveGState()
        context.setAlpha(lineOpacity)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.setLineWidth(1)
        context.setLineCap(.round)

        context.setShadow(offset: CGSize(width: 0, height: -1), blur: 1, color: CGColor(gray: 0, alpha: 0.35))
        for line in lines {
            context.setStrokeColor(line.color.cgColor)
            context.setFillColor(line.color.cgColor)
            for index in line.points.indices.dropFirst() {
                let progress = Double(index) / Double(line.points.count - 1)
                let intensity = line.highlighted ? 0.66 : 0.31
                context.setAlpha(progress * intensity)
                context.move(to: line.points[index - 1])
                context.addLine(to: line.points[index])
                context.strokePath()
            }
            if let course = line.course {
                let radians = course * .pi / 180
                for (index, distance) in [14.0, 20.0, 26.0].enumerated() {
                    let x = line.aircraft.x + sin(radians) * distance
                    let y = line.aircraft.y + cos(radians) * distance
                    let intensity = line.highlighted ? 0.72 : 0.46
                    context.setAlpha(intensity * (1 - Double(index) * 0.24))
                    context.fillEllipse(in: CGRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8))
                }
            }
        }
        context.endTransparencyLayer()
        context.restoreGState()
    }
}
