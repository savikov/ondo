import AppKit
import SwiftUI

/// Both the menu header and the status item use the same 18-point artwork.
enum Trajectory {
    static let resting = image(armed: false)
    static let active = image(armed: true)
    static let usesSystemHighlight: Bool = {
        #if compiler(>=6.4)
        if #available(macOS 27, *) { return true }
        #endif
        return false
    }()
    static let expanded = button(progress: 1)
    static let dot = CGPoint(x: 14.62, y: 4.1)
    static let stroke: CGPath = {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 2.45, y: 13.95))
        path.addCurve(to: CGPoint(x: 8.25, y: 8.5),
                      control1: CGPoint(x: 2.45, y: 2.2), control2: CGPoint(x: 9.8, y: 1.65))
        path.addCurve(to: CGPoint(x: 13.7, y: 8.25),
                      control1: CGPoint(x: 6.62, y: 15.7), control2: CGPoint(x: 12.35, y: 15.5))
        return path
    }()

    static func button(progress: CGFloat) -> NSImage {
        // AppKit adds 10 pt on each side of the expanded status item.
        let width: CGFloat = usesSystemHighlight ? 28 : 48
        let icon = NSImage(size: NSSize(width: width, height: 24), flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            let pill = NSBezierPath(roundedRect: rect, xRadius: 12, yRadius: 12)
            pill.addClip()
            if !usesSystemHighlight {
                NSColor.black.withAlphaComponent(0.13 * progress).setFill()
                pill.fill()
            }
            if progress < 1 {
                context.saveGState()
                context.translateBy(x: rect.midX - 9, y: rect.midY - 9 + 20 * progress)
                context.setAlpha(1 - progress)
                drawMark(in: context, armed: false)
                context.restoreGState()
            }
            NSColor.black.withAlphaComponent(max(0, (progress - 0.32) / 0.68)).setStroke()
            let chevron = NSBezierPath()
            chevron.move(to: NSPoint(x: rect.midX - 4, y: rect.midY + 2))
            chevron.line(to: NSPoint(x: rect.midX, y: rect.midY - 2))
            chevron.line(to: NSPoint(x: rect.midX + 4, y: rect.midY + 2))
            chevron.lineCapStyle = .round
            chevron.lineJoinStyle = .round
            chevron.lineWidth = 1.55
            chevron.stroke()
            return true
        }
        icon.isTemplate = true
        return icon
    }

    private static func image(armed: Bool) -> NSImage {
        let icon = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            drawMark(in: context, armed: armed)
            return true
        }
        icon.isTemplate = true
        return icon
    }

    private static func drawMark(in context: CGContext, armed: Bool) {
        NSColor.black.set()
        context.addPath(stroke)
        context.setLineWidth(armed ? 2.85 : 2.24)
        context.setLineCap(.round)
        context.strokePath()
        let radius: CGFloat = armed ? 2.55 : 2.18
        context.fillEllipse(in: CGRect(x: dot.x - radius, y: dot.y - radius,
                                       width: 2 * radius, height: 2 * radius))
    }
}

struct MenuMark: View {
    let visible: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let drawn = visible || reduceMotion
        ZStack(alignment: .topLeading) {
            Path(Trajectory.stroke)
                .trim(from: 0, to: drawn ? 1 : 0)
                .stroke(style: StrokeStyle(lineWidth: 2.24, lineCap: .round))
                .animation(visible ? .timingCurve(0.3, 0, 0.2, 1, duration: 0.30).delay(0.07)
                                   : .easeInOut(duration: 0.18), value: drawn)
            Circle()
                .frame(width: 4.36, height: 4.36)
                .scaleEffect(drawn ? 1 : 0)
                .position(Trajectory.dot)
                .animation(visible ? .spring(response: 0.23, dampingFraction: 0.72).delay(0.29)
                                   : .easeOut(duration: 0.09), value: drawn)
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }
}
