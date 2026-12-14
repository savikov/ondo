import AppKit

/// Monochrome artwork in menu-bar points. AppKit supplies the menu's foreground color.
enum Trajectory {
    static let resting = image(armed: false)
    static let active = image(armed: true)

    private static func image(armed: Bool) -> NSImage {
        let icon = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.set()
            let stroke = NSBezierPath()
            stroke.move(to: NSPoint(x: 2.45, y: 13.95))
            stroke.curve(to: NSPoint(x: 8.25, y: 8.5),
                         controlPoint1: NSPoint(x: 2.45, y: 2.2), controlPoint2: NSPoint(x: 9.8, y: 1.65))
            stroke.curve(to: NSPoint(x: 13.7, y: 8.25),
                         controlPoint1: NSPoint(x: 6.62, y: 15.7), controlPoint2: NSPoint(x: 12.35, y: 15.5))
            stroke.lineWidth = armed ? 2.85 : 2.24
            stroke.lineCapStyle = .round
            stroke.stroke()
            let radius = armed ? 2.55 : 2.18
            NSBezierPath(ovalIn: NSRect(x: 14.62 - radius, y: 4.1 - radius,
                                       width: 2 * radius, height: 2 * radius)).fill()
            return true
        }
        icon.isTemplate = true
        return icon
    }
}
