import XCTest
@testable import TZCore

final class SwipeTests: XCTestCase {
    private func engine(rect: NormRect = NormRect(x: 0, y: 0, w: 1, h: 1)) -> ZoneEngine {
        var z = Zone.make(.swipe, rect: rect)
        z.swipe = SwipeConfig(left: [ActionRef("key.press", ["combo": "left"])],
                              right: [ActionRef("key.press", ["combo": "right"])],
                              up: [ActionRef("key.press", ["combo": "up"])],
                              down: [ActionRef("key.press", ["combo": "down"])])
        return ZoneEngine(profile: Profile(name: "Swipe", zones: [z]))
    }

    func testRecognizesAllFourDirections() {
        let cases: [(Double, Double, Trigger)] = [(0.2, 0.5, .swipeLeft), (0.8, 0.5, .swipeRight),
                                                (0.5, 0.2, .swipeUp), (0.5, 0.8, .swipeDown)]
        for (x, y, trigger) in cases {
            let e = engine()
            var events: [EngineEvent] = []
            e.onEvent = { events.append($0) }
            e.process(touches: [TouchPoint(id: 1, x: 0.5, y: 0.5)], time: 0)
            XCTAssertTrue(events.isEmpty)
            e.process(touches: [TouchPoint(id: 1, x: x, y: y)], time: 0.1)
            e.process(touches: [], time: 0.2)
            XCTAssertEqual(events.count, 1)
            guard case .fire(_, _, _, let fired) = events.first else { XCTFail(); continue }
            XCTAssertEqual(fired, trigger)
        }
    }

    func testRejectsJitterAndAmbiguousDiagonal() {
        let e = engine()
        var events: [EngineEvent] = []
        e.onEvent = { events.append($0) }
        e.process(touches: [TouchPoint(id: 1, x: 0.5, y: 0.5)], time: 0)
        e.process(touches: [TouchPoint(id: 1, x: 0.56, y: 0.5)], time: 0.1)
        e.process(touches: [TouchPoint(id: 1, x: 0.8, y: 0.8)], time: 0.2)
        e.process(touches: [], time: 0.3)
        XCTAssertTrue(events.isEmpty)
    }

    func testSwipeCapturedOutsideZoneFiresOnlyOnceEvenAfterReversing() {
        let e = engine(rect: NormRect(x: 0.4, y: 0.4, w: 0.2, h: 0.2))
        var events: [EngineEvent] = []
        e.onEvent = { events.append($0) }
        e.process(touches: [TouchPoint(id: 1, x: 0.5, y: 0.5)], time: 0)
        e.process(touches: [TouchPoint(id: 1, x: 0.9, y: 0.5)], time: 0.1)
        e.process(touches: [TouchPoint(id: 1, x: 0.1, y: 0.5)], time: 0.2)
        e.tick(time: 2)
        e.process(touches: [], time: 2.1)
        XCTAssertEqual(events.count, 1)
        XCTAssertFalse(e.needsTick)
    }

    func testTouchStartingOutsideZoneCannotEnterAndSwipe() {
        let e = engine(rect: NormRect(x: 0.4, y: 0.4, w: 0.2, h: 0.2))
        var events: [EngineEvent] = []
        e.onEvent = { events.append($0) }
        for (i, x) in [0.1, 0.5, 0.9].enumerated() {
            e.process(touches: [TouchPoint(id: 1, x: x, y: 0.5)], time: Double(i) * 0.1)
        }
        XCTAssertTrue(events.isEmpty)
    }

    func testPalmAndCancelledSwipeNeverFire() {
        let e = engine()
        var events: [EngineEvent] = []
        e.onEvent = { events.append($0) }
        e.process(touches: [TouchPoint(id: 1, x: 0.5, y: 0.5, size: 9)], time: 0)
        e.process(touches: [TouchPoint(id: 1, x: 0.9, y: 0.5)], time: 0.1)
        e.cancelAll()
        e.process(touches: [], time: 0.2)
        e.process(touches: [TouchPoint(id: 2, x: 0.5, y: 0.5)], time: 1)
        e.cancelAll()
        e.process(touches: [], time: 1.1)
        XCTAssertTrue(events.isEmpty)
    }
}
