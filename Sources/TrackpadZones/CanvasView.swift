import SwiftUI
import TZCore

/// The editor canvas: a trackpad-shaped board where zones are drawn, moved and resized.
struct CanvasView: View {
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var store: EditorStore
    @ObservedObject var model: AppModel
    @ObservedObject var state: TouchPreviewState

    private enum Drag {
        case drawing(start: NormPoint, kind: ZoneKind)
        case moving(id: UUID, origin: NormRect, grabDX: Double, grabDY: Double)
        case resizing(id: UUID, origin: NormRect)
    }
    @State private var drag: Drag?
    @State private var draft: NormRect?

    var body: some View {
        let p = store.profile
        GeometryReader { geo in
            let board = boardSize(in: geo.size, aspect: p.aspectRatio)
            ZStack {

                boardView(board, p)
                    .environment(\.colorScheme, p.overlay.theme == .system ? scheme : (p.overlay.theme == .light ? .light : .dark))
                    .frame(width: board.width, height: board.height)
                    .id(model.currentPageID)
                    .transition(Studio.reveal)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(reduceMotion || !p.overlay.animate ? nil : Studio.settle, value: model.currentPageID)
        }
    }

    private func boardSize(in avail: CGSize, aspect: Double) -> CGSize {
        let w = max(100, avail.width - 56), h = max(100, avail.height - 48)
        return w / h > aspect ? CGSize(width: h * aspect, height: h) : CGSize(width: w, height: w / aspect)
    }

    private func boardView(_ size: CGSize, _ p: Profile) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(p.overlay.theme == .dark || (p.overlay.theme == .system && scheme == .dark)
                      ? Color(white: 0.095) : Color(white: 0.91))
                .shadow(color: .black.opacity(0.13), radius: 16, y: 10)
                .shadow(color: .black.opacity(0.09), radius: 2, y: 2)
            gridLines(size)
            RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.primary.opacity(0.13), lineWidth: 1)

            ForEach(store.zones.sorted { $0.layer < $1.layer }) { z in
                let selected = store.selection == z.id
                ZStack(alignment: .bottomTrailing) {
                    ZoneView(zone: z, size: CGSize(width: z.rect.w * size.width, height: z.rect.h * size.height),
                             pressed: state.snapshot.pressed,
                             sliderValue: state.snapshot.sliderValues[z.id] ?? (z.slider?.source == .brightness ? 0.38 : 0.67),
                             inputText: z.kind == .input ? "1234" : "",
                             statusText: z.kind == .status ? "12:30" : "",
                             alwaysShowBorder: p.overlay.borders == .always, animate: p.overlay.animate)
                    if selected {
                        Rectangle().fill(Color.clear)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Studio.signal, lineWidth: 2))
                        Circle().fill(Studio.signal).frame(width: 12, height: 12)
                            .overlay(Circle().stroke(.white, lineWidth: 1.5))
                            .frame(width: 24, height: 24).contentShape(Rectangle()).offset(x: 12, y: 12)
                            .accessibilityLabel("Resize zone")
                            .gesture(resizeGesture(z, size))
                    }
                }
                .frame(width: z.rect.w * size.width, height: z.rect.h * size.height)
                .contentShape(Rectangle())
                .offset(x: z.rect.x * size.width, y: z.rect.y * size.height)
                .onTapGesture { store.selection = z.id; store.selectedCell = nil }
                .gesture(moveGesture(z, size))
            }

            if let d = draft {
                RoundedRectangle(cornerRadius: 6).stroke(Studio.signal, style: StrokeStyle(lineWidth: 2, dash: [5]))
                    .background(Studio.signal.opacity(0.15))
                    .frame(width: d.w * size.width, height: d.h * size.height)
                    .offset(x: d.x * size.width, y: d.y * size.height)
            }

            // Live fingers from the real trackpad.
            ForEach(state.snapshot.touches, id: \.id) { t in
                TouchDot(palm: state.snapshot.rejectedPalms.contains(t.id))
                    .position(x: t.x * size.width, y: t.y * size.height)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .gesture(drawGesture(size))
    }

    private func gridLines(_ size: CGSize) -> some View {
        Canvas { ctx, sz in
            guard store.snapToGrid else { return }
            var path = Path()
            let n = Int((1 / store.gridStep).rounded())
            for i in 1..<n {
                for j in 1..<n {
                    let x = sz.width * CGFloat(i) / CGFloat(n), y = sz.height * CGFloat(j) / CGFloat(n)
                    path.addEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
                }
            }
            ctx.fill(path, with: .color(.primary.opacity(0.22)))
        }.allowsHitTesting(false)
    }

    // MARK: Gestures

    private func norm(_ pt: CGPoint, _ size: CGSize) -> NormPoint {
        NormPoint(x: min(max(Double(pt.x / size.width), 0), 1), y: min(max(Double(pt.y / size.height), 0), 1))
    }

    /// Dragging on empty board space draws a new zone of the chosen kind.
    private func drawGesture(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .local)
            .onChanged { v in
                if drag == nil { drag = .drawing(start: norm(v.startLocation, size), kind: store.newKind) }
                guard case .drawing(let s, _) = drag else { return }
                let e = norm(v.location, size)
                draft = NormRect(x: min(s.x, e.x), y: min(s.y, e.y), w: abs(e.x - s.x), h: abs(e.y - s.y))
            }
            .onEnded { _ in
                defer { drag = nil; draft = nil }
                guard case .drawing(_, let kind) = drag, let d = draft, d.w > 0.03, d.h > 0.03 else { return }
                store.addZone(kind, rect: store.snap(d))
            }
    }

    private func moveGesture(_ z: Zone, _ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .onChanged { v in
                if drag == nil {
                    store.selection = z.id
                    store.checkpoint()
                    drag = .moving(id: z.id, origin: z.rect, grabDX: 0, grabDY: 0)
                }
                guard case .moving(let id, let o, _, _) = drag else { return }
                let dx = Double(v.translation.width / size.width), dy = Double(v.translation.height / size.height)
                var r = NormRect(x: o.x + dx, y: o.y + dy, w: o.w, h: o.h)
                if store.snapToGrid { r.x = (r.x / store.gridStep).rounded() * store.gridStep; r.y = (r.y / store.gridStep).rounded() * store.gridStep }
                r = r.clamped()
                store.liveEditZone(id) { $0.rect = r }
            }
            .onEnded { _ in drag = nil }
    }

    private func resizeGesture(_ z: Zone, _ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { v in
                if drag == nil { store.checkpoint(); drag = .resizing(id: z.id, origin: z.rect) }
                guard case .resizing(let id, let o) = drag else { return }
                let dx = Double(v.translation.width / size.width), dy = Double(v.translation.height / size.height)
                var r = NormRect(x: o.x, y: o.y, w: max(0.03, o.w + dx), h: max(0.03, o.h + dy))
                if store.snapToGrid { r = r.snapped(to: store.gridStep) }
                r = r.clamped()
                store.liveEditZone(id) { $0.rect = r }
            }
            .onEnded { _ in drag = nil }
    }
}
