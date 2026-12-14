import Foundation

/// One finger in contact with the trackpad. Coordinates: normalized, TOP-LEFT origin.
public struct TouchPoint: Equatable, Sendable {
    public var id: Int
    public var x: Double
    public var y: Double
    /// Contact weight as reported by the hardware — used to reject palms.
    public var size: Double
    public var deviceID: UInt64

    public init(id: Int, x: Double, y: Double, size: Double = 0.5, deviceID: UInt64 = 0) {
        self.id = id; self.x = x; self.y = y; self.size = size; self.deviceID = deviceID
    }
}

public enum Trigger: String, Sendable { case tap, longPress, forceClick, twoFinger, threeFinger, autoRepeat, swipeLeft, swipeRight, swipeUp, swipeDown }

public enum EngineEvent: Equatable, Sendable {
    /// Run these actions (in order).
    case fire(actions: [ActionRef], zoneID: UUID, cell: Int?, trigger: Trigger)
    /// A slider changed; `value` is 0...1.
    case slider(zoneID: UUID, value: Double)
}

/// What the overlay needs to draw right now.
public struct EngineSnapshot: Equatable, Sendable {
    public struct Pressed: Hashable, Sendable {
        public var zoneID: UUID
        public var cell: Int?
    }
    public var pressed: Set<Pressed> = []
    public var touches: [TouchPoint] = []
    public var rejectedPalms: Set<Int> = []
    public var sliderValues: [UUID: Double] = [:]

    public init() {}
}

/// Hit-testing, capture, tap / long-press / auto-repeat / slider logic.
///
/// Pure and deterministic: time is always passed in, nothing is scheduled here.
/// Feed it frames with `process(touches:time:)` and call `tick(time:)` while `needsTick` is true.
public final class ZoneEngine {
    private struct Active {
        var zoneID: UUID
        var cell: Int?
        var deviceID: UInt64
        var startTime: Double
        var startX: Double
        var startY: Double
        var moved = false
        var resolved = false
        var swipeFired = false
        var nextRepeat: Double?
        var bindings: Bindings
    }

    public private(set) var profile: Profile
    public private(set) var pageID: UUID
    public var onEvent: ((EngineEvent) -> Void)?

    private var active: [Int: Active] = [:]
    private var palms: Set<Int> = []
    private var lastTouches: [TouchPoint] = []
    private var sliderValues: [UUID: Double] = [:]
    private var ignored: Set<Int> = []
    private var pendingEvents: [EngineEvent] = []
    private var generation = 0

    public init(profile: Profile) { self.profile = profile; pageID = profile.pages[0].id }

    public func setProfile(_ profile: Profile) {
        cancelAll()
        self.profile = profile
        if !profile.pages.contains(where: { $0.id == pageID }) { pageID = profile.pages[0].id }
        sliderValues = sliderValues.filter { id, _ in profile.zones.contains { $0.id == id } }
    }

    /// Switching cancels gestures and requires every held finger to lift before it can act again.
    @discardableResult
    public func setPage(_ id: UUID) -> Bool {
        guard id != pageID, profile.pages.contains(where: { $0.id == id }) else { return false }
        let held = ignored.union(lastTouches.map(\.id))
        cancelAll()
        ignored = held
        pageID = id
        return true
    }

    public func setSliderValue(_ zoneID: UUID, _ value: Double) { sliderValues[zoneID] = min(max(value, 0), 1) }

    /// True while a long-press or auto-repeat deadline can still pass.
    public var needsTick: Bool {
        active.values.contains { a in
            (!a.resolved && !a.moved && !a.bindings.longPress.isEmpty && (!a.bindings.hasChord || group(a).count == 1)) || a.nextRepeat != nil
        }
    }

    public var snapshot: EngineSnapshot {
        var s = EngineSnapshot()
        for a in active.values { s.pressed.insert(.init(zoneID: a.zoneID, cell: a.cell)) }
        s.touches = lastTouches
        s.rejectedPalms = palms
        s.sliderValues = sliderValues
        return s
    }

    // MARK: Hit testing

    /// The interactive zone under a point; the highest layer wins, ties go to the later zone.
    public func hitTest(x: Double, y: Double) -> Zone? {
        let p = NormPoint(x: x, y: y)
        var best: (zone: Zone, order: Int)?
        for (i, z) in profile.zones(on: pageID).enumerated() where z.kind.isInteractive && z.rect.contains(p) {
            if let b = best {
                if z.layer > b.zone.layer || (z.layer == b.zone.layer && i > b.order) { best = (z, i) }
            } else { best = (z, i) }
        }
        return best?.zone
    }

    public static func cellIndex(in zone: Zone, x: Double, y: Double) -> Int? {
        guard let g = zone.grid, zone.rect.w > 0, zone.rect.h > 0 else { return nil }
        let u = min(max((x - zone.rect.x) / zone.rect.w, 0), 0.9999)
        let v = min(max((y - zone.rect.y) / zone.rect.h, 0), 0.9999)
        return Int(v * Double(g.rows)) * g.cols + Int(u * Double(g.cols))
    }

    public static func sliderValue(in zone: Zone, x: Double, y: Double) -> Double {
        let orientation = zone.slider?.orientation ?? .vertical
        let raw: Double
        switch orientation {
        case .vertical: raw = 1 - (y - zone.rect.y) / max(zone.rect.h, 0.0001)
        case .horizontal: raw = (x - zone.rect.x) / max(zone.rect.w, 0.0001)
        }
        return min(max(raw, 0), 1)
    }

    // MARK: Input

    public func process(touches: [TouchPoint], time: Double) {
        lastTouches = touches
        let present = Set(touches.map(\.id))
        ignored.formIntersection(present)

        // Lifted fingers.
        for id in active.keys.sorted() where !present.contains(id) { lift(id, time: time) }
        palms = palms.intersection(present)

        for t in touches {
            if ignored.contains(t.id) { continue }
            if t.size > profile.tuning.palmSize {
                // Palm: never allowed to trigger anything, and kills a gesture it started.
                palms.insert(t.id)
                if active[t.id] != nil { active[t.id] = nil }
                continue
            }
            if palms.contains(t.id) { continue }

            if var a = active[t.id] {
                move(&a, id: t.id, touch: t)
                active[t.id] = a
            } else {
                begin(t, time: time)
            }
        }
        deliverEvents()
    }

    private func begin(_ t: TouchPoint, time: Double) {
        guard let zone = hitTest(x: t.x, y: t.y) else { ignored.insert(t.id); return }
        var a = Active(zoneID: zone.id, cell: nil, deviceID: t.deviceID, startTime: time, startX: t.x, startY: t.y,
                       bindings: zone.bindings)

        switch zone.kind {
        case .slider:
            let v = ZoneEngine.sliderValue(in: zone, x: t.x, y: t.y)
            sliderValues[zone.id] = v
            pendingEvents.append(.slider(zoneID: zone.id, value: v))
        case .swipe:
            a.bindings = Bindings()
        case .grid:
            guard let idx = ZoneEngine.cellIndex(in: zone, x: t.x, y: t.y),
                  let cell = zone.grid?.cells[safe: idx] else { return }
            a.cell = idx
            a.bindings = cell.bindings
            armPress(&a, time: time)
        default:
            armPress(&a, time: time)
        }
        active[t.id] = a
    }

    private func group(_ a: Active) -> [Int] {
        active.compactMap { id, other in
            other.zoneID == a.zoneID && other.cell == a.cell && other.deviceID == a.deviceID ? id : nil
        }
    }

    /// The system pressure event lacks a contact ID. Never guess between overlapping contacts.
    public func forceClick() {
        guard lastTouches.count == 1, let id = lastTouches.first?.id, var a = active[id],
              !a.resolved, !a.moved, let actions = a.bindings.forceClick, !actions.isEmpty else { return }
        a.resolved = true
        active[id] = a
        pendingEvents.append(.fire(actions: actions, zoneID: a.zoneID, cell: a.cell, trigger: .forceClick))
        deliverEvents()
    }

    /// Fires immediately when there is no long-press competing for the touch.
    private func armPress(_ a: inout Active, time: Double) {
        guard a.bindings.firesOnPress else { return }
        if !a.bindings.tap.isEmpty {
            pendingEvents.append(.fire(actions: a.bindings.tap, zoneID: a.zoneID, cell: a.cell, trigger: .tap))
        }
        if a.bindings.autoRepeat, !a.bindings.tap.isEmpty {
            a.nextRepeat = time + profile.tuning.repeatDelay
        }
    }

    private func move(_ a: inout Active, id: Int, touch t: TouchPoint) {
        // Zone keeps ownership even when the finger leaves its bounds.
        guard let zone = profile.zones.first(where: { $0.id == a.zoneID }) else { return }
        if zone.kind == .slider {
            let v = ZoneEngine.sliderValue(in: zone, x: t.x, y: t.y)
            if abs(v - (sliderValues[zone.id] ?? -1)) >= 0.002 {
                sliderValues[zone.id] = v
                pendingEvents.append(.slider(zoneID: zone.id, value: v))
            }
            return
        }
        let dx = t.x - a.startX, dy = t.y - a.startY
        if zone.kind == .swipe {
            guard !a.swipeFired, let cfg = zone.swipe else { return }
            let threshold = max(cfg.minimumDistance, 0.02)
            let direction: SwipeDirection
            let trigger: Trigger
            if abs(dx) >= threshold, abs(dx) >= abs(dy) * 1.35 {
                direction = dx < 0 ? .left : .right
                trigger = dx < 0 ? .swipeLeft : .swipeRight
            } else if abs(dy) >= threshold, abs(dy) >= abs(dx) * 1.35 {
                direction = dy < 0 ? .up : .down
                trigger = dy < 0 ? .swipeUp : .swipeDown
            } else { return }
            a.swipeFired = true
            let actions = cfg.actions(for: direction)
            if !actions.isEmpty {
                pendingEvents.append(.fire(actions: actions, zoneID: a.zoneID, cell: nil, trigger: trigger))
            }
            return
        }
        if !a.moved, (dx * dx + dy * dy).squareRoot() > profile.tuning.tapSlop {
            a.moved = true
            // Dragging off a button that waits for long-press / release cancels the gesture;
            // auto-repeat on an already-fired press keeps going.
            if !a.bindings.firesOnPress { a.nextRepeat = nil }
        }
    }

    private func lift(_ id: Int, time: Double) {
        guard let a = active[id] else { return }
        if a.bindings.hasChord {
            let ids = group(a)
            if ids.count > 1 {
                let clean = ids.allSatisfy { active[$0]?.resolved == false && active[$0]?.moved == false }
                for member in ids { active[member]?.resolved = true }
                active[id] = nil
                let actions = ids.count == 2 ? a.bindings.twoFinger : a.bindings.threeFinger
                if clean, ids.count <= 3, let actions, !actions.isEmpty {
                    pendingEvents.append(.fire(actions: actions, zoneID: a.zoneID, cell: a.cell,
                                               trigger: ids.count == 2 ? .twoFinger : .threeFinger))
                }
                return
            }
        }
        active[id] = nil
        // Deferred tap: fires on release if it was a clean tap.
        if !a.bindings.firesOnPress, !a.resolved, !a.moved, !a.bindings.tap.isEmpty {
            pendingEvents.append(.fire(actions: a.bindings.tap, zoneID: a.zoneID, cell: a.cell, trigger: .tap))
        }
    }

    /// Advances long-press and auto-repeat timers.
    public func tick(time: Double) {
        for (id, var a) in active {
            var changed = false
            if !a.resolved, !a.moved, !a.bindings.longPress.isEmpty,
               (!a.bindings.hasChord || group(a).count == 1), time - a.startTime >= profile.tuning.longPressSeconds {
                a.resolved = true
                changed = true
                pendingEvents.append(.fire(actions: a.bindings.longPress, zoneID: a.zoneID, cell: a.cell, trigger: .longPress))
            }
            if var next = a.nextRepeat, time >= next {
                // Catch up without bursting if the tick was late.
                let interval = max(profile.tuning.repeatInterval, 0.01)
                if time - next > interval * 4 { next = time }
                pendingEvents.append(.fire(actions: a.bindings.tap, zoneID: a.zoneID, cell: a.cell, trigger: .autoRepeat))
                a.nextRepeat = next + interval
                changed = true
            }
            if changed { active[id] = a }
        }
        deliverEvents()
    }

    private func deliverEvents() {
        let events = pendingEvents
        pendingEvents.removeAll(keepingCapacity: true)
        let current = generation
        for event in events {
            guard generation == current else { break }
            onEvent?(event)
        }
    }

    /// Mode ended (or profile changed): drop everything without firing anything.
    public func cancelAll() {
        generation += 1
        pendingEvents.removeAll()
        active.removeAll()
        palms.removeAll()
        ignored.removeAll()
        lastTouches = []
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
