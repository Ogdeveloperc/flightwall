import CoreGraphics

@MainActor
enum LucidePlane {
    // Lucide plane.svg in its original 24 × 24 coordinate system. The nose points northeast.
    private static let outline: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 17.8, y: 19.2))
        path.addLine(to: CGPoint(x: 16, y: 11))
        path.addLine(to: CGPoint(x: 19.5, y: 7.5))
        path.addCurve(to: CGPoint(x: 21, y: 3), control1: CGPoint(x: 21, y: 6), control2: CGPoint(x: 21.5, y: 4))
        path.addCurve(to: CGPoint(x: 16.5, y: 4.5), control1: CGPoint(x: 20, y: 2.5), control2: CGPoint(x: 18, y: 3))
        path.addLine(to: CGPoint(x: 13, y: 8))
        path.addLine(to: CGPoint(x: 4.8, y: 6.2))
        path.addCurve(to: CGPoint(x: 3.7, y: 6.7), control1: CGPoint(x: 4.3, y: 6.1), control2: CGPoint(x: 3.9, y: 6.3))
        path.addLine(to: CGPoint(x: 3.4, y: 7.2))
        path.addCurve(to: CGPoint(x: 3.7, y: 8.5), control1: CGPoint(x: 3.2, y: 7.7), control2: CGPoint(x: 3.3, y: 8.2))
        path.addLine(to: CGPoint(x: 9, y: 12))
        path.addLine(to: CGPoint(x: 7, y: 15))
        path.addLine(to: CGPoint(x: 4, y: 15))
        path.addLine(to: CGPoint(x: 3, y: 16))
        path.addLine(to: CGPoint(x: 6, y: 18))
        path.addLine(to: CGPoint(x: 8, y: 21))
        path.addLine(to: CGPoint(x: 9, y: 20))
        path.addLine(to: CGPoint(x: 9, y: 17))
        path.addLine(to: CGPoint(x: 12, y: 15))
        path.addLine(to: CGPoint(x: 15.5, y: 20.3))
        path.addCurve(to: CGPoint(x: 16.8, y: 20.6), control1: CGPoint(x: 15.8, y: 20.7), control2: CGPoint(x: 16.3, y: 20.8))
        path.addLine(to: CGPoint(x: 17.3, y: 20.4))
        path.addCurve(to: CGPoint(x: 17.8, y: 19.2), control1: CGPoint(x: 17.7, y: 20.1), control2: CGPoint(x: 17.9, y: 19.7))
        path.closeSubpath()
        return path.copy()!
    }()

    static func draw(in context: CGContext, center: CGPoint, course: Double?, size: CGFloat, color: CGColor, fill: CGColor, lineWidth: CGFloat = 1.2) {
        context.saveGState()
        context.translateBy(x: center.x, y: center.y)
        if let course {
            context.rotate(by: (45 - course) * .pi / 180)
        }
        let scale = size / 24
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -12, y: -12)
        context.setLineWidth(lineWidth)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setStrokeColor(color)
        context.setAlpha(0.94)
        context.setShadow(offset: CGSize(width: 0, height: -1), blur: 2, color: CGColor(gray: 0, alpha: 0.8))
        context.addPath(outline)
        context.setFillColor(fill)
        context.drawPath(using: .fillStroke)
        context.restoreGState()
    }
}
