import SwiftUI
import TZCore

/// The two faces share a readout. Wave reserves space for it, Tide paints beneath it.
struct SliderFace: View {
    let zone: Zone
    let size: CGSize
    let value: Double?
    let tint: Color
    let active: Bool
    @Environment(\.colorScheme) private var scheme

    private var config: SliderConfig { zone.slider ?? SliderConfig() }
    private var vertical: Bool { config.orientation == .vertical }
    private var length: CGFloat { max(1, vertical ? size.height : size.width) }
    private var cross: CGFloat { max(1, vertical ? size.width : size.height) }
    private var dark: Bool { scheme == .dark }
    private var pad: CGFloat { min(20, cross * 0.13, length * 0.09) }
    private var showTitle: Bool { (above ? size.width : heading) >= 115 && size.height >= 64 && !(above && vertical && size.width < 155) }
    private var showNumber: Bool { config.showValue && (active || (size.width >= 52 && size.height >= 45)) }
    private var above: Bool { size.height > size.width * (vertical ? 0.72 : 0.38) }
    private var leading: Bool { showTitle || (above && size.width > 94) }
    private var heading: CGFloat {
        guard max(size.width, size.height) > 96, min(size.width, size.height) >= 34 else { return 0 }
        if above { return min(size.height * (vertical ? 0.40 : 0.64), showNumber ? 106 : 44) }
        return min(size.width * 0.43, size.width >= 106 && size.height >= 52 ? 145 : 62)
    }

    var body: some View {
        let level = value.map { min(1, max(0, $0)) }
        ZStack(alignment: .topLeading) {
            if config.appearance == .tide, let level {
                tide(level)
            } else {
                wave(level)
            }
            if heading > 0 {
                readout(level)
                    .frame(width: above ? size.width : heading,
                           height: above ? heading : size.height, alignment: leading ? .leading : .center)
            } else if active && showNumber {
                reading(level, size: min(18, cross * 0.55)).padding(3)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 4))
                    .frame(width: size.width, height: size.height)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func readout(_ level: Double?) -> some View {
        let big = above ? min(56, size.width * 0.37, heading * 0.54) : min(48, size.height * 0.44, heading * 0.37)
        return VStack(alignment: leading ? .leading : .center, spacing: 2) {
            if showTitle || !showNumber || (above && heading >= 56) {
                HStack(spacing: 6) {
                    if let icon = zone.icon, !icon.isEmpty {
                        Image(systemName: icon).font(.system(size: min(17, cross * 0.16), weight: .medium))
                    }
                    if showTitle || zone.icon?.isEmpty != false {
                        Text(zone.label).font(.body.weight(.medium)).lineLimit(1).minimumScaleFactor(0.65)
                    }
                }
            }
            if showNumber { reading(level, size: big) }
        }
        .padding(.horizontal, pad)
        .offset(y: above && !vertical && showNumber ? min(7, heading * 0.07) : 0)
        .shadow(color: (dark ? Color.black : Color.white).opacity(0.32), radius: 4)
    }

    private func reading(_ level: Double?, size: CGFloat) -> some View {
        let digits = config.source == .script ? 2 : 0
        let text = level.map { config.mapped($0).formatted(.number.precision(.fractionLength(0...digits))) } ?? "—"
        return (Text(text).font(.system(size: size, weight: .regular)).tracking(-size * 0.045)
                + Text(level != nil && config.source != .script ? "\u{2009}%" : "")
                    .font(.system(size: max(8, size * 0.32))).foregroundColor(.primary.opacity(0.72)))
            .lineLimit(1).minimumScaleFactor(0.35)
    }

    private func wave(_ level: Double?) -> some View {
        let margin = min(21, length * 0.083)
        let along = above == vertical
        let start = along ? heading + margin * 0.4 : margin
        let breadth = cross - (along ? 0 : heading)
        let mid = cross - breadth / 2
        let span = max(1, length - start - margin)
        let peak = start + span * (level.map { vertical ? 1 - $0 : $0 } ?? 0.5)
        let center = UnitPoint(x: vertical ? mid / cross : peak / length, y: vertical ? peak / length : mid / cross)
        let color = level == nil ? Color.gray : tint
        let ink = dark ? Color.white : .black
        let depth = dark ? Color(red: 0.06, green: 0.06, blue: 0.10) : Color.white
        let glow = config.source == .brightness ? Color.cyan : Color(red: 0.61, green: 0.49, blue: 1)
        return ZStack {
            LinearGradient(colors: [depth, color.opacity(dark ? 0.33 : 0.12), color.opacity(dark ? 0.89 : 0.36)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [(level != nil && zone.colorHex == nil ? glow : color).opacity(dark ? 0.91 : 0.38), .clear],
                           center: center, startRadius: 0, endRadius: min(length * 0.72, breadth * 2.4))
            RadialGradient(colors: [Color.white.opacity(active ? 0.56 : 0.28), .clear],
                           center: center, startRadius: 0, endRadius: min(span * 0.49, breadth * 1.15))
            Canvas { context, _ in
                func point(_ axis: CGFloat, _ offset: CGFloat) -> CGPoint {
                    vertical ? CGPoint(x: mid + offset, y: axis) : CGPoint(x: axis, y: mid + offset)
                }
                let count = max(4, min(90, Int(span / (cross > 115 ? 4.7 : 3.9))))
                let width = min(2.2, span / CGFloat(count) * 0.5)
                let height = min(35, breadth * (vertical ? 0.33 : 0.42))
                var lit = Path(), dim = Path()
                for n in 0...count {
                    let pos = start + span * CGFloat(n) / CGFloat(count)
                    let distance = (pos - peak) / min(24, span * 0.11)
                    let bump = level == nil ? 0 : exp(-distance * distance)
                    let amp = height * ((n.isMultiple(of: 10) ? 0.37 : 0.28) + (active ? 0.66 : 0.52) * bump)
                    if level != nil && (vertical ? pos >= peak : pos <= peak) {
                        lit.move(to: point(pos, -amp)); lit.addLine(to: point(pos, amp))
                    } else {
                        dim.move(to: point(pos, -amp)); dim.addLine(to: point(pos, amp))
                    }
                }
                for (path, alpha) in [(dim, 0.32), (lit, 0.94)] {
                    context.stroke(path, with: .color(ink.opacity(alpha)),
                                   style: StrokeStyle(lineWidth: width, lineCap: .round))
                }
                guard level != nil else { return }
                var needle = Path()
                needle.move(to: point(peak, -height)); needle.addLine(to: point(peak, height))
                context.stroke(needle, with: .color(ink), style: StrokeStyle(lineWidth: width + 0.45, lineCap: .round))
            }
        }
    }

    private func tide(_ level: Double) -> some View {
        let center = UnitPoint(x: vertical ? 0.52 : level, y: vertical ? 1 - level : 0.5)
        let ink = dark ? Color.white : .black
        return ZStack {
            RadialGradient(colors: [tint, tint.opacity(0.48), .clear], center: center,
                           startRadius: 0, endRadius: cross * 0.95)
            Canvas { ctx, _ in
                // Work in a common coordinate system: depth increases toward the low end.
                func point(_ offset: CGFloat, _ depth: CGFloat) -> CGPoint {
                    vertical ? CGPoint(x: offset, y: depth) : CGPoint(x: length - depth, y: offset)
                }
                let depth = (1 - level) * length
                var curve = Path()
                for n in 0...48 {
                    let t = CGFloat(n) / 48
                    let shift = sin(t * 5 + level * 3) * min(6, depth, length - depth, cross * 0.045)
                    let p = point(t * cross, depth + shift)
                    if n == 0 { curve.move(to: p) } else { curve.addLine(to: p) }
                }
                var fill = curve
                fill.addLine(to: point(cross, length)); fill.addLine(to: point(0, length)); fill.closeSubpath()
                let colors = [Color.white.opacity(0.75), tint.opacity(0.9), tint.opacity(0.32)]
                ctx.fill(fill, with: .linearGradient(Gradient(colors: colors), startPoint: point(0, depth - 3),
                                                     endPoint: point(0, length)))
                ctx.stroke(curve, with: .color(.white.opacity(0.85)), lineWidth: 1.2)
                let count = max(5, Int(length / 32) * 5)
                var marks = Path()
                for i in 0...count {
                    let d = 10 + max(0, length - 20) * CGFloat(i) / CGFloat(count)
                    marks.move(to: point(cross-8, d))
                    marks.addLine(to: point(cross - (i.isMultiple(of: 5) ? 16 : 12), d))
                }
                ctx.stroke(marks, with: .color(ink.opacity(0.6)), lineWidth: 1)
            }
            RadialGradient(colors: [(dark ? Color.black : .white).opacity(0.63), .clear], center: .topLeading,
                           startRadius: 0, endRadius: max(heading, cross * 0.8))
        }
    }
}
