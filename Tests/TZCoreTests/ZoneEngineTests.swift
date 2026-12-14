import XCTest
@testable import TZCore

final class ZoneEngineTests: XCTestCase {
    private func makeEngine(_ zones: [Zone], tuning: Tuning = Tuning()) -> (ZoneEngine, () -> [EngineEvent]) {
        let engine = ZoneEngine(profile: Profile(name: "t", zones: zones, tuning: tuning))
        var events: [EngineEvent] = []
        engine.onEvent = { events.append($0) }
        return (engine, { events })
    }

    private func button(_ rect: NormRect, layer: Int = 0, bindings: Bindings) -> Zone {
        var z = Zone.make(.button, rect: rect, layer: layer)
        z.bindings = bindings
        return z
    }

    private let tapA = [ActionRef("key.press", ["combo": "a"])]
    private let longB = [ActionRef("key.press", ["combo": "b"])]

    func testTapFiresOnPressWhenNoLongPress() {
        let z = button(NormRect(x: 0, y: 0, w: 0.5, h: 0.5), bindings: Bindings(tap: tapA))
        let (e, events) = makeEngine([z])
        e.process(touches: [TouchPoint(id: 1, x: 0.2, y: 0.2)], time: 0)
        XCTAssertEqual(events().count, 1)
        e.process(touches: [], time: 0.1)
        XCTAssertEqual(events().count, 1, "must not fire again on release")
    }

    func testTapOutsideAnyZoneDoesNothing() {
        let z = button(NormRect(x: 0, y: 0, w: 0.2, h: 0.2), bindings: Bindings(tap: tapA))
        let (e, events) = makeEngine([z])
        e.process(touches: [TouchPoint(id: 1, x: 0.9, y: 0.9)], time: 0)
        XCTAssertTrue(events().isEmpty)
    }

    func testHigherLayerWinsOnOverlap() {
        let low = button(NormRect(x: 0, y: 0, w: 1, h: 1), layer: 0, bindings: Bindings(tap: tapA))
        let high = button(NormRect(x: 0.4, y: 0.4, w: 0.2, h: 0.2), layer: 5, bindings: Bindings(tap: longB))
        let (e, _) = makeEngine([low, high])
        XCTAssertEqual(e.hitTest(x: 0.5, y: 0.5)?.id, high.id)
        XCTAssertEqual(e.hitTest(x: 0.1, y: 0.1)?.id, low.id)
    }

    func testDeferredTapWhenLongPressConfigured() {
        let z = button(NormRect(x: 0, y: 0, w: 1, h: 1), bindings: Bindings(tap: tapA, longPress: longB))
        let (e, events) = makeEngine([z])
        e.process(touches: [TouchPoint(id: 1, x: 0.5, y: 0.5)], time: 0)
        XCTAssertTrue(events().isEmpty, "tap waits for release")
        e.process(touches: [], time: 0.1)
        XCTAssertEqual(events().count, 1)
        if case .fire(_, _, _, let t) = events()[0] { XCTAssertEqual(t, .tap) } else { XCTFail() }
    }

    func testLongPressFiresAndSuppressesTap() {
        let z = button(NormRect(x: 0, y: 0, w: 1, h: 1), bindings: Bindings(tap: tapA, longPress: longB))
        let (e, events) = makeEngine([z])
        e.process(touches: [TouchPoint(id: 1, x: 0.5, y: 0.5)], time: 0)
        XCTAssertTrue(e.needsTick)
        e.tick(time: 0.2)
        XCTAssertTrue(events().isEmpty)
        e.tick(time: 0.5)
        XCTAssertEqual(events().count, 1)
        e.process(touches: [], time: 0.6)
        XCTAssertEqual(events().count, 1, "no extra tap after a long press")
    }

    func testMovingAwayCancelsDeferredTap() {
        let z = button(NormRect(x: 0, y: 0, w: 1, h: 1), bindings: Bindings(tap: tapA, longPress: longB))
        let (e, events) = makeEngine([z])
        e.process(touches: [TouchPoint(id: 1, x: 0.2, y: 0.5)], time: 0)
        e.process(touches: [TouchPoint(id: 1, x: 0.8, y: 0.5)], time: 0.05)
        e.process(touches: [], time: 0.1)
        e.tick(time: 1)
        XCTAssertTrue(events().isEmpty)
    }

    func testAutoRepeatAfterDelay() {
        var t = Tuning(); t.repeatDelay = 0.4; t.repeatInterval = 0.1
        let z = button(NormRect(x: 0, y: 0, w: 1, h: 1), bindings: Bindings(tap: tapA, autoRepeat: true))
        let (e, events) = makeEngine([z], tuning: t)
        e.process(touches: [TouchPoint(id: 1, x: 0.5, y: 0.5)], time: 0)
        XCTAssertEqual(events().count, 1)
        e.tick(time: 0.3)
        XCTAssertEqual(events().count, 1)
        e.tick(time: 0.41)
        XCTAssertEqual(events().count, 2)
        e.tick(time: 0.52)
        XCTAssertEqual(events().count, 3)
        e.process(touches: [], time: 0.6)
        XCTAssertFalse(e.needsTick)
        e.tick(time: 2)
        XCTAssertEqual(events().count, 3)
    }

    func testSliderCapturedAfterLeavingBounds() {
        var z = Zone.make(.slider, rect: NormRect(x: 0.1, y: 0.1, w: 0.1, h: 0.8))
        z.slider = SliderConfig(source: .volume, orientation: .vertical)
        let (e, events) = makeEngine([z])
        e.process(touches: [TouchPoint(id: 1, x: 0.15, y: 0.9)], time: 0)   // bottom -> ~0
        e.process(touches: [TouchPoint(id: 1, x: 0.95, y: 0.1)], time: 0.1) // way outside, top -> 1
        let values: [Double] = events().compactMap {
            if case .slider(_, let v) = $0 { return v } else { return nil }
        }
        XCTAssertEqual(values.count, 2)
        XCTAssertEqual(values[0], 0, accuracy: 0.001)
        XCTAssertEqual(values[1], 1, accuracy: 0.001)
    }

    func testGridCellsFireTheirOwnBindings() {
        var z = Zone.make(.grid, rect: NormRect(x: 0, y: 0, w: 1, h: 1))
        var cells = Array(repeating: GridCell(), count: 4)
        for i in 0..<4 { cells[i].bindings = Bindings(tap: [ActionRef("input.append", ["char": "\(i)"])]) }
        z.grid = GridConfig(rows: 2, cols: 2, cells: cells)
        let (e, events) = makeEngine([z])
        e.process(touches: [TouchPoint(id: 1, x: 0.9, y: 0.9)], time: 0)
        guard case .fire(let actions, _, let cell, _) = events().first else { return XCTFail() }
        XCTAssertEqual(cell, 3)
        XCTAssertEqual(actions.first?.params["char"], "3")
    }

    func testPalmIsIgnored() {
        let z = button(NormRect(x: 0, y: 0, w: 1, h: 1), bindings: Bindings(tap: tapA))
        let (e, events) = makeEngine([z])
        e.process(touches: [TouchPoint(id: 1, x: 0.5, y: 0.5, size: 9)], time: 0)
        XCTAssertTrue(events().isEmpty)
        XCTAssertTrue(e.snapshot.rejectedPalms.contains(1))
    }

    func testCancelAllDropsGesturesWithoutFiring() {
        let z = button(NormRect(x: 0, y: 0, w: 1, h: 1), bindings: Bindings(tap: tapA, longPress: longB))
        let (e, events) = makeEngine([z])
        e.process(touches: [TouchPoint(id: 1, x: 0.5, y: 0.5)], time: 0)
        e.cancelAll()
        e.process(touches: [], time: 0.1)
        e.tick(time: 2)
        XCTAssertTrue(events().isEmpty)
        XCTAssertTrue(e.snapshot.pressed.isEmpty)
    }

    func testPressedSnapshotTracksFingers() {
        let z = button(NormRect(x: 0, y: 0, w: 1, h: 1), bindings: Bindings(tap: tapA))
        let (e, _) = makeEngine([z])
        e.process(touches: [TouchPoint(id: 1, x: 0.5, y: 0.5)], time: 0)
        XCTAssertEqual(e.snapshot.pressed.count, 1)
        e.process(touches: [], time: 0.1)
        XCTAssertTrue(e.snapshot.pressed.isEmpty)
    }
}
