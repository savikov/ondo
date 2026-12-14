import SwiftUI
import TZCore

/// A zone drawn the way it looks on the overlay. Used by the live overlay and the editor canvas.
struct ZoneView: View {
    let zone: Zone
    let size: CGSize
    var pressed: Set<EngineSnapshot.Pressed> = []
    var sliderValue: Double?
    var inputText = ""
    var statusText = ""
    var alwaysShowBorder = true
    var animate = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    private var accent: Color {
        guard let slider = zone.slider else { return Studio.signal }
        if slider.appearance == .wave {
            switch slider.source {
            case .volume: return Color(red: 0.30, green: 0.24, blue: 0.89)
            case .brightness: return Color(red: 0.02, green: 0.49, blue: 0.69)
            case .script: break
            }
        }
        return slider.source.pigment
    }
    private var motion: Animation? { animate && !reduceMotion ? Studio.release : nil }

    private var tint: Color { Color(hex: zone.colorHex) ?? accent }
    private var zonePressed: Bool { pressed.contains { $0.zoneID == zone.id && $0.cell == nil } }
    private func cellPressed(_ i: Int) -> Bool { pressed.contains { $0.zoneID == zone.id && $0.cell == i } }
    private var anyPressed: Bool { pressed.contains { $0.zoneID == zone.id } }

    private var primaryButton: Bool { zone.bindings.tap.first?.action == "media.playPause" }
    private var shortSide: CGFloat { min(size.width, size.height) }
    private var radius: CGFloat {
        if zone.label.isEmpty && zone.bindings.tap.first?.action.hasPrefix("media.") == true { return shortSide / 2 }
        return min(24, shortSide * (zone.kind == .slider ? 0.20 : 0.28))
    }
    private var fontSize: CGFloat { max(9, min(shortSide * 0.30, 36)) }
    private var pressedInk: Color { scheme == .dark ? .black : .white }

    var body: some View {
        ZStack { content }
            .frame(width: size.width, height: size.height)
    }

    private func surface(_ corner: CGFloat, on: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .circular)
        let dark = scheme == .dark
        let key = zone.kind == .grid
        let top = dark ? Color(white: key ? 0.145 : 0.10) : .white
        let bottom = dark ? Color(white: key ? 0.105 : 0.074) : Color(white: 0.94)
        let highlight = dark ? Color(red: 0.86, green: 0.93, blue: 1) : Color(red: 0.08, green: 0.32, blue: 0.86)
        let fill = on ? highlight : (primaryButton ? Color.primary : nil)
        return shape.fill(LinearGradient(colors: [fill ?? top, fill ?? bottom], startPoint: .top, endPoint: .bottom))
            .overlay {
                if !primaryButton && zone.colorHex != nil {
                    shape.fill(tint.opacity(on ? 0.24 : 0.15))
                }
                if alwaysShowBorder || on {
                    shape.strokeBorder(on ? tint.opacity(0.65) : Color.primary.opacity(0.075), lineWidth: 0.9)
                }
            }
    }

    @ViewBuilder private var content: some View {
        switch zone.kind {
        case .button, .swipe:
            surface(radius, on: zonePressed)
                .overlay(labelStack)
                .scaleEffect(zonePressed && motion != nil ? 0.965 : 1)
                .animation(zonePressed ? nil : motion, value: zonePressed)
        case .grid:
            gridView
        case .slider:
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            SliderFace(zone: zone, size: size, value: sliderValue, tint: tint, active: anyPressed)
                .background(scheme == .dark ? Color(red: 0.06, green: 0.06, blue: 0.10) : Color.white)
                .clipShape(shape)
                .overlay {
                    if alwaysShowBorder || anyPressed {
                        shape.strokeBorder(Color.primary.opacity(anyPressed ? 0.6 : 0.11), lineWidth: 1)
                    }
                }
        case .input:
            HStack(spacing: 4) {
                Text(inputText.isEmpty ? zone.label : inputText)
                    .font(.system(size: max(10, size.height * 0.65), weight: .regular))
                    .tracking(-size.height * 0.025)
                    .foregroundColor(inputText.isEmpty ? .primary.opacity(0.55) : Color(hex: zone.colorHex) ?? .primary)
                    .lineLimit(1).minimumScaleFactor(0.28).truncationMode(.head)
                Capsule().fill(tint).frame(width: 2, height: size.height * 0.56)
            }
            .padding(.horizontal, min(14, shortSide * 0.18))
            .frame(width: size.width, height: size.height, alignment: .trailing)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.primary.opacity(0.16)).frame(height: 1).padding(.horizontal, 6)
            }
        case .status:
            surface(radius, on: false).overlay(statusLabel)
        case .label:
            Text(zone.label).font(.system(size: zone.labelSize ?? fontSize * 0.8))
                .foregroundColor(Color(hex: zone.colorHex) ?? .primary).minimumScaleFactor(0.4).lineLimit(2).multilineTextAlignment(.center)
                .shadow(color: scheme == .dark ? .black : .white, radius: 3)
        }
    }

    @ViewBuilder private var statusLabel: some View {
        if zone.status?.source == .track {
            HStack(spacing: shortSide * 0.14) {
                Canvas { context, size in
                    context.scaleBy(x: size.width, y: size.height)
                    for i in 0..<32 {
                        let t = CGFloat(i) / 32
                        var line = Path()
                        line.move(to: CGPoint(x: 0, y: 0.58 + t * 0.6))
                        line.addCurve(to: CGPoint(x: 1, y: 0.16 + t * 0.8),
                                      control1: CGPoint(x: 0.4, y: -0.1 + t * 0.74),
                                      control2: CGPoint(x: 0.6, y: 1 - t))
                        context.stroke(line, with: .color(.white.opacity(0.7)), lineWidth: 0.012)
                    }
                }
                    .frame(width: shortSide * 0.63, height: shortSide * 0.63)
                    .background(tint)
                    .clipShape(RoundedRectangle(cornerRadius: shortSide * 0.15))
                VStack(alignment: .leading, spacing: 2) {
                    Text(statusText.isEmpty || statusText == "—" ? "No track" : statusText)
                        .font(.system(size: min(20, shortSide * 0.22), weight: .medium))
                    if !zone.label.isEmpty { Text(zone.label).foregroundColor(.secondary).font(.caption) }
                }
                .lineLimit(1).minimumScaleFactor(0.65)
            }
            .padding(.horizontal, shortSide * 0.18)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(spacing: 1) {
                if !zone.label.isEmpty { Text(zone.label).font(.caption).lineLimit(1).minimumScaleFactor(0.7).foregroundColor(.secondary) }
                Text(statusText.isEmpty ? "—" : statusText)
                    .font(.system(size: fontSize, weight: .medium))
                    .foregroundColor(tint).lineLimit(1).minimumScaleFactor(0.4)
            }.padding(4)
        }
    }

    private var labelStack: some View {
        VStack(spacing: 2) {
            if let icon = zone.icon, !icon.isEmpty {
                Image(systemName: icon).font(.system(size: fontSize, weight: .medium))
            }
            if !zone.label.isEmpty {
                Text(zone.label).font(.callout.weight(.medium)).lineLimit(1).minimumScaleFactor(0.6)
            }
        }.foregroundColor(primaryButton || zonePressed ? pressedInk : .primary).padding(3)
    }

    private var gridView: some View {
        let g = zone.grid ?? GridConfig(rows: 1, cols: 1)
        let stepX = size.width / CGFloat(g.cols), stepY = size.height / CGFloat(g.rows)
        let gap = min(5, min(stepX, stepY) * 0.08)
        let cw = stepX - gap, ch = stepY - gap
        return ZStack(alignment: .topLeading) {
            ForEach(0..<(g.rows * g.cols), id: \.self) { i in
                let r = i / g.cols, c = i % g.cols
                let cell = g.cells[i]
                let on = cellPressed(i)
                surface(min(11, min(cw, ch) * 0.18), on: on)
                    .overlay(
                        Group {
                            if let icon = cell.icon, !icon.isEmpty {
                                Image(systemName: icon).font(.system(size: min(cw, ch) * 0.36, weight: .medium))
                            } else {
                                Text(cell.label).font(.system(size: min(cw, ch) * 0.43, weight: .regular))
                            }
                        }.foregroundColor(on ? pressedInk : .primary).lineLimit(1).minimumScaleFactor(0.4))
                    .frame(width: cw, height: ch)
                    .scaleEffect(on && motion != nil ? 0.955 : 1)
                    .animation(on ? nil : motion, value: on)
                    .offset(x: CGFloat(c) * stepX + gap / 2, y: CGFloat(r) * stepY + gap / 2)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

struct TouchDot: View {
    var palm = false
    var body: some View {
        Circle().fill(palm ? Color.red.opacity(0.45) : .white.opacity(0.12))
            .frame(width: 18, height: 18)
            .overlay(Circle().stroke(palm ? Color.red : .white, lineWidth: 1.5))
            .shadow(color: .black.opacity(0.65), radius: 2)
            .allowsHitTesting(false)
    }
}

/// The panel is transparent, so the backdrop must sample windows behind it.
private struct Backdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .hudWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// The on-screen mirror of the trackpad.
struct OverlayView: View {
    @ObservedObject var state: OverlayState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder private func panel(_ zones: [Zone], _ w: CGFloat, _ h: CGFloat) -> some View {
        let bounds = zones.reduce(CGRect.null) { area, zone in
            let r = zone.rect
            return area.union(CGRect(x: r.x * w, y: r.y * h, width: r.w * w, height: r.h * h))
        }
        if !bounds.isNull {
            let pad = min(12, w / 56)
            let rect = bounds.insetBy(dx: -pad, dy: -pad).intersection(CGRect(x: 0, y: 0, width: w, height: h))
            let corner = min(32, rect.height * 0.16, rect.width * 0.16)
            let base = scheme == .dark ? Color(red: 0.024, green: 0.028, blue: 0.04) : Color(white: 0.89)
            // Keep the material inside the tint's antialiased perimeter.
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(base.opacity(reduceTransparency ? 1 : 0.91))
                .background {
                    if !reduceTransparency {
                        Backdrop()
                            .clipShape(RoundedRectangle(cornerRadius: max(0, corner - 1), style: .continuous))
                            .padding(1)
                    }
                }
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
        }
    }

    var body: some View {
        let p = state.profile
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height - (p.pages.count > 1 ? 24 : 0)
            let zones = p.zones(on: state.pageID ?? p.pages[0].id).sorted { $0.layer < $1.layer }
            VStack(spacing: 8) {
                ZStack(alignment: .topLeading) {
                    ForEach(zones) { z in
                        ZoneView(zone: z,
                                 size: CGSize(width: z.rect.w * w, height: z.rect.h * h),
                                 pressed: state.snapshot.pressed,
                                 sliderValue: state.snapshot.sliderValues[z.id],
                                 inputText: state.inputText,
                                 statusText: state.statusTexts[z.id] ?? "",
                                 alwaysShowBorder: p.overlay.borders == .always, animate: p.overlay.animate)
                            .offset(x: z.rect.x * w, y: z.rect.y * h)
                    }
                    .transition(.opacity)
                    .animation(p.overlay.animate && !reduceMotion ? Studio.release : nil, value: state.pageID)

                    if p.overlay.showTouchDots {
                        ForEach(state.snapshot.touches, id: \.id) { t in
                            let palm = state.snapshot.rejectedPalms.contains(t.id)
                            TouchDot(palm: palm)
                                .position(x: t.x * w, y: t.y * h)
                        }
                    }
                }
                .frame(width: w, height: h, alignment: .topLeading)
                .background { panel(zones, w, h) }

                if p.pages.count > 1, let page = p.pages.first(where: { $0.id == state.pageID }) {
                    Text("\(page.name) · \((p.pages.firstIndex(where: { $0.id == page.id }) ?? 0) + 1)/\(p.pages.count)")
                        .font(.caption.weight(.medium)).foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 16).background(Capsule().fill(.black.opacity(reduceTransparency ? 1 : 0.75)))
                }
            }
            .opacity(reduceTransparency ? 1 : p.overlay.opacity)
        }
    }
}
