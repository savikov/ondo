import XCTest
import TZCore

final class AdvancedGestureTests: XCTestCase {
    let a = TouchPoint(id: 1, x: 0.3, y: 0.4)
    let b = TouchPoint(id: 2, x: 0.4, y: 0.4)
    let c = TouchPoint(id: 3, x: 0.6, y: 0.4)
    var events = [Trigger]()
    func makeEngine() -> ZoneEngine {
        var zone = Zone.make(.button, rect: NormRect(x: 0, y: 0, w: 1, h: 1))
        zone.bindings = Bindings(tap: [ActionRef("tap")], longPress: [ActionRef("long")])
        zone.bindings.forceClick = [ActionRef("force")]
        zone.bindings.twoFinger = [ActionRef("two")]
        zone.bindings.threeFinger = [ActionRef("three")]
        let engine = ZoneEngine(profile: Profile(name: "Test", zones: [zone]))
        engine.onEvent = { [weak self] in if case .fire(_, _, _, let trigger) = $0 { self?.events.append(trigger) } }
        return engine
    }

    func testForceCompetesWithTapAndHold() {
        let e = makeEngine()
        e.process(touches: [a], time: 0)
        e.forceClick(); e.forceClick(); e.tick(time: 1)
        e.process(touches: [], time: 2)
        XCTAssertEqual(events, [.forceClick])
    }

    func testChordFiresOnceOnFirstLiftAndUsesPeakCount() {
        let e = makeEngine()
        e.process(touches: [a], time: 0)
        e.process(touches: [a,b], time: 0.01)
        e.process(touches: [a,b,c], time: 0.02)
        e.tick(time: 1)
        e.process(touches: [b,c], time: 1.1)
        e.process(touches: [], time: 1.2)
        XCTAssertEqual(events, [.threeFinger])
    }

    func testPairAndPalm() {
        let e = makeEngine()
        var palm = c; palm.size = 10
        e.process(touches: [a,b,palm], time: 0)
        e.process(touches: [], time: 0.1)
        XCTAssertEqual(events, [.twoFinger])
    }

    func testDevicesCannotCombineAndAmbiguousForceIgnored() {
        let e = makeEngine()
        var other = b; other.deviceID = 12
        e.process(touches: [a,other], time: 0)
        e.forceClick()
        e.process(touches: [], time: 0.1)
        XCTAssertEqual(events, [.tap, .tap])
    }

    func testAdvancedBindingsIncludedInScriptReview() throws {
        var p = makeEngine().profile
        p.zones[0].bindings.forceClick = [ActionRef("script.shell")]
        p.zones[0].bindings.twoFinger = [ActionRef("script.http")]
        XCTAssertEqual(ActionCatalog.scriptActions(in: try ProfileCodec.decode(ProfileCodec.encode(p))).count, 2)
    }
}
