import AppKit
import ApplicationServices

@MainActor
final class MarkerView: NSView {
    var onDetails: ((Bool) -> Void)?
    /// Size of the whole marker (icon, mark and text), 1 is the default.
    var scale: CGFloat = 1 { didSet { if scale != oldValue { needsDisplay = true } } }
    /// How far the shadow sits from the icon; 0 draws none.
    var shadowDepth: CGFloat = 0 { didSet { if shadowDepth != oldValue { needsDisplay = true } } }
    private var label = ""
    private var route: String?
    private var course: Double?
    private var color = NSColor.white
    private var logo: NSImage?
    private var logoSize = NSSize.zero
    private var tail: NSImage?
    private let labelFont = NSFont.systemFont(ofSize: 11, weight: .medium)
    private let routeFont = NSFont.systemFont(ofSize: 10)
    private var pressTimer: Timer?
    private var pressedAt: NSPoint?
    private var isHolding = false

    init() {
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityHelp(L("Ayrıntılar için basılı tutun."))
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        cancelPress()
        pressedAt = NSEvent.mouseLocation
        let timer = Timer(timeInterval: 0.5, target: self, selector: #selector(startHold), userInfo: nil, repeats: false)
        pressTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    /// A right click should behave like a right click on the bare desktop, so the marker lets it through.
    override func rightMouseDown(with event: NSEvent) {
        cancelPress()
        guard let window else { return }
        // Posting a click needs the Accessibility permission. Without it, let the next click through instead.
        guard AXIsProcessTrusted() else {
            window.ignoresMouseEvents = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak window] in window?.ignoresMouseEvents = false }
            return
        }
        let location = NSEvent.mouseLocation
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let point = CGPoint(x: location.x, y: primaryHeight - location.y)
        // The window server needs a moment to stop routing clicks here; posting at once sends the click back to us.
        window.ignoresMouseEvents = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            for type in [CGEventType.rightMouseDown, .rightMouseUp] {
                CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .right)?.post(tap: .cghidEventTap)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak window] in window?.ignoresMouseEvents = false }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !isHolding, let pressedAt else { return }
        let position = NSEvent.mouseLocation
        if hypot(position.x - pressedAt.x, position.y - pressedAt.y) > 8 {
            cancelPress()
        }
    }

    override func mouseUp(with event: NSEvent) {
        cancelPress()
    }

    func update(label: String, route: String?, course: Double?, color: NSColor, logo: NSImage?, tail: NSImage? = nil) -> (size: NSSize, iconX: CGFloat) {
        if label != self.label || route != self.route {
            self.label = label
            self.route = route
            setAccessibilityLabel(route.map { "\(label), \($0)" } ?? label)
            needsDisplay = true
        }
        if course != self.course || color != self.color {
            self.course = course
            self.color = color
            needsDisplay = true
        }
        if tail !== self.tail {
            self.tail = tail
            needsDisplay = true
        }
        if logo !== self.logo {
            self.logo = logo
            logoSize = logo.map(Self.fittedSize) ?? .zero
            needsDisplay = true
        }
        let titleWidth = (label as NSString).size(withAttributes: [.font: labelFont]).width
        let routeWidth = ((route ?? "") as NSString).size(withAttributes: [.font: routeFont]).width
        let size = NSSize(width: ceil(33 + logoSlot + max(titleWidth, routeWidth)), height: route == nil ? 24 : 34)
        return (NSSize(width: ceil(size.width * scale), height: ceil(size.height * scale)), (labelOnLeft ? size.width - 13 : 13) * scale)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.scaleBy(x: scale, y: scale)
        let bounds = NSRect(x: 0, y: 0, width: self.bounds.width / scale, height: self.bounds.height / scale)
        let iconX = labelOnLeft ? bounds.width - 13 : 13
        if shadowDepth > 0 {
            LucidePlane.draw(in: context, center: CGPoint(x: iconX + shadowDepth, y: bounds.midY - shadowDepth), course: course, size: 19,
                             color: CGColor(gray: 0, alpha: 0.4), fill: CGColor(gray: 0, alpha: 0.25))
        }
        LucidePlane.draw(in: context, center: CGPoint(x: iconX, y: bounds.midY), course: course, size: 19, color: textColor.cgColor, fill: textColor.withAlphaComponent(0.35).cgColor)
        let textX: CGFloat = labelOnLeft ? 5 : 27
        if let tail {
            tail.draw(in: NSRect(x: textX, y: (bounds.height - Self.tailSize.height) / 2, width: Self.tailSize.width, height: Self.tailSize.height),
                      from: .zero, operation: .sourceOver, fraction: 1)
        } else if let logo {
            drawLogo(logo, textX: textX)
        }
        let shift = logoSlot
        drawText(label, font: labelFont, y: route == nil ? 5 : 17, x: textX + shift)
        if let route {
            drawText(route, font: routeFont, y: 5, x: tail == nil ? textX : textX + shift)
        }
    }

    private static let logoHeight: CGFloat = 12
    private static let tailSize = NSSize(width: 17, height: 21)

    private static func fittedSize(_ image: NSImage) -> NSSize {
        guard image.size.width > 0, image.size.height > 0 else { return .zero }
        let scale = min(logoHeight / image.size.height, 30 / image.size.width)
        return NSSize(width: ceil(image.size.width * scale), height: ceil(image.size.height * scale))
    }

    /// Width taken by the airline mark next to the label, including its padding and gap.
    private var logoSlot: CGFloat { tail != nil ? Self.tailSize.width + 5 : (logo == nil ? 0 : logoSize.width + 6 + 4) }

    private func drawLogo(_ logo: NSImage, textX: CGFloat) {
        let pill = NSRect(x: textX, y: (route == nil ? 5 : 17) - 0.5, width: logoSize.width + 6, height: logoSize.height + 4)
        NSColor.white.withAlphaComponent(0.94).setFill()
        NSBezierPath(roundedRect: pill, xRadius: 3, yRadius: 3).fill()
        logo.draw(in: NSRect(x: pill.minX + 3, y: pill.minY + 2, width: logoSize.width, height: logoSize.height),
                  from: .zero, operation: .sourceOver, fraction: 1)
    }

    private var labelOnLeft: Bool {
        guard let course else { return false }
        return sin(course * .pi / 180) > 0.65
    }

    /// Label colour: the airline colour, lifted so it stays readable, on a dark halo.
    private var textColor: NSColor {
        guard let rgb = color.usingColorSpace(.sRGB) else { return .white }
        if rgb.brightnessComponent < 0.05 { return .black }
        guard rgb.saturationComponent > 0.12 else { return .white }
        return NSColor(hue: rgb.hueComponent, saturation: min(rgb.saturationComponent, 0.5), brightness: 1, alpha: 1)
    }

    private func drawText(_ string: String, font: NSFont, y: CGFloat, x: CGFloat) {
        let shadow = NSShadow()
        let halo: NSColor = textColor == .black ? .white : .black
        shadow.shadowColor = halo.withAlphaComponent(0.95)
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.shadowBlurRadius = 3
        (string as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [
            .font: font, .foregroundColor: textColor, .shadow: shadow,
            .strokeColor: halo.withAlphaComponent(0.4), .strokeWidth: -1.5,
        ])
    }

    @objc private func startHold() {
        pressTimer = nil
        guard NSEvent.pressedMouseButtons & 1 != 0, pressedAt != nil else {
            cancelPress()
            return
        }
        isHolding = true
        onDetails?(true)
    }

    func cancelPress() {
        pressTimer?.invalidate()
        pressTimer = nil
        pressedAt = nil
        if isHolding {
            isHolding = false
            onDetails?(false)
        }
    }
}
