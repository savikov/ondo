import XCTest
import CMultitouch
import TZCore
@testable import TZPlatform

final class TouchSourceTests: XCTestCase {
    private func send(_ source: TouchSource, device: UInt64 = 1, down: Bool, time: Double) {
        var touch = TZRawTouch()
        touch.identifier = 1; touch.state = 4
        touch.x = 0.5; touch.y = 0.5; touch.size = 0.5
        if down {
            withUnsafePointer(to: &touch) { source.receive(device: device, touches: $0, count: 1, time: time) }
        } else {
            source.receive(device: device, touches: nil, count: 0, time: time)
        }
    }

    private func drain() {
        let done = expectation(description: "Main queue drained")
        DispatchQueue.main.async { done.fulfill() }
        wait(for: [done], timeout: 2)
    }

    private func engine(longPress: Bool = false) -> ZoneEngine {
        var zone = Zone.make(.button, rect: NormRect(x: 0, y: 0, w: 1, h: 1))
        zone.bindings = Bindings(tap: [ActionRef("input.append", ["char": "1"])],
                                 longPress: longPress ? [ActionRef("input.append", ["char": "2"])] : [])
        return ZoneEngine(profile: Profile(name: "Test", zones: [zone]))
    }

    func testOtherDeviceCannotLiftOrRetriggerHeldFinger() {
        let source = TouchSource(), engine = engine()
        var fires = 0
        engine.onEvent = { if case .fire = $0 { fires += 1 } }
        source.onFrame = { engine.process(touches: $0, time: $1) }
        source.isActive = true
        send(source, down: true, time: 1); drain()
        send(source, device: 2, down: false, time: 1.01); drain()
        XCTAssertEqual(engine.snapshot.pressed.count, 1)
        send(source, down: true, time: 1.02); drain()
        XCTAssertEqual(fires, 1)
    }

    func testDeviceIDsDoNotCollideAndLiftsAreIndependent() {
        let source = TouchSource()
        var frames: [[TouchPoint]] = []
        source.onFrame = { points, _ in frames.append(points) }
        source.isActive = true
        // These device ids collided in the old device % 97 mapping.
        send(source, device: 1, down: true, time: 1)
        send(source, device: 98, down: true, time: 1.01)
        send(source, device: 1, down: false, time: 1.02)
        drain()
        XCTAssertEqual(frames.map(\.count), [1, 2, 1])
        guard frames.count == 3, frames[1].count == 2, frames[2].count == 1 else { return }
        XCTAssertEqual(Set(frames[1].map(\.id)).count, 2)
        XCTAssertNotEqual(frames[0].first?.id, frames[2].first?.id)
    }

    func testQuickTapSurvivesUntilMainQueueDrains() {
        for deferred in [false, true] {
            let source = TouchSource(), engine = engine(longPress: deferred)
            var fires = 0
            engine.onEvent = { if case .fire = $0 { fires += 1 } }
            source.onFrame = { engine.process(touches: $0, time: $1) }
            source.isActive = true
            send(source, down: true, time: 1)
            send(source, down: false, time: 1.01)
            drain()
            XCTAssertEqual(fires, 1, "Deferred: \(deferred)")
            XCTAssertTrue(engine.snapshot.pressed.isEmpty)
        }
    }

    func testSeveralQuickTapsPreserveOrderAndTimestamps() {
        let source = TouchSource()
        var times: [Double] = [], counts: [Int] = []
        source.onFrame = { counts.append($0.count); times.append($1) }
        source.isActive = true
        for i in 0..<4 { send(source, down: i % 2 == 0, time: Double(i)) }
        drain()
        XCTAssertEqual(counts, [1, 0, 1, 0])
        XCTAssertEqual(times, [0, 1, 2, 3])
    }

    func testExistingContactsAreIgnoredOnEveryDeviceUntilTheirOwnLift() {
        let source = TouchSource()
        send(source, device: 1, down: true, time: 0)
        send(source, device: 2, down: true, time: 0)
        source.isActive = true
        var counts: [Int] = []
        source.onFrame = { points, _ in counts.append(points.count) }
        send(source, device: 1, down: false, time: 1)
        send(source, device: 2, down: true, time: 2)
        send(source, device: 1, down: true, time: 3)
        drain()
        XCTAssertEqual(counts, [0, 0, 1])
    }

    func testQueuedFramesDoNotLeakIntoNextSession() {
        let source = TouchSource()
        var times: [Double] = []
        source.onFrame = { _, time in times.append(time) }
        source.isActive = true
        send(source, down: true, time: 1)
        source.isActive = false
        send(source, down: false, time: 2)
        source.isActive = true
        send(source, down: true, time: 3)
        drain()
        XCTAssertEqual(times, [3])
    }

    func testDisarmingDuringDeliveryDropsRestOfOldBatch() {
        let source = TouchSource()
        var delivered = 0
        source.onFrame = { _, _ in
            delivered += 1
            source.isActive = false
            source.isActive = true
        }
        source.isActive = true
        send(source, down: true, time: 1)
        send(source, down: false, time: 2)
        drain()
        XCTAssertEqual(delivered, 1)
        source.onFrame = nil
    }
}
