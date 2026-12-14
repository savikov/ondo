import XCTest
@testable import TZCore

final class PageTests: XCTestCase {
    private func profile() -> Profile {
        let pages = [OverlayPage(name: "Numbers"), OverlayPage(name: "Media")]
        var a = Zone.make(.button, rect: NormRect(x: 0, y: 0, w: 1, h: 1))
        a.pageID = pages[0].id
        a.bindings = Bindings(tap: [ActionRef("overlay.nextPage")])
        var b = Zone.make(.button, rect: a.rect, layer: 10)
        b.pageID = pages[1].id
        b.bindings = Bindings(tap: [ActionRef("input.append", ["char": "2"])])
        return Profile(name: "Pages", zones: [a, b], pages: pages)
    }

    func testVersionOneProfileMigratesWithoutLosingLayoutOrActions() throws {
        let original = Templates.defaultProfile()
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: ProfileCodec.encode(original)) as? [String: Any])
        json["version"] = 1
        json.removeValue(forKey: "pages")
        var zones = try XCTUnwrap(json["zones"] as? [[String: Any]])
        for i in zones.indices { zones[i].removeValue(forKey: "pageID"); zones[i].removeValue(forKey: "swipe") }
        json["zones"] = zones
        let migrated = try ProfileCodec.decode(JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(migrated.version, Profile.currentVersion)
        XCTAssertEqual(migrated.pages.count, 1)
        XCTAssertEqual(migrated.activation, original.activation)
        XCTAssertEqual(migrated.overlay, original.overlay)
        XCTAssertEqual(migrated.zones.map(\.id), original.zones.map(\.id))
        var expected = original.zones
        for i in expected.indices { expected[i].pageID = migrated.pages[0].id }
        XCTAssertEqual(migrated.zones, expected)
        XCTAssertEqual(migrated.zones(on: migrated.pages[0].id).count, zones.count)
    }

    func testMultiplePagesAndSwipeBindingsRoundTrip() throws {
        var p = profile()
        var swipe = Zone.make(.swipe, rect: NormRect(x: 0, y: 0, w: 1, h: 0.2))
        swipe.pageID = p.pages[1].id
        swipe.swipe?.up = [ActionRef("overlay.showPage", ["page": p.pages[0].id.uuidString])]
        p.zones.append(swipe)
        XCTAssertEqual(try ProfileCodec.decode(ProfileCodec.encode(p)), p)
    }

    func testNavigationWrapsAndRejectsMissingDestination() {
        let p = profile(), first = p.pages[0].id, second = p.pages[1].id
        XCTAssertEqual(p.destination(for: .next, from: first), second)
        XCTAssertEqual(p.destination(for: .next, from: second), first)
        XCTAssertEqual(p.destination(for: .previous, from: first), second)
        XCTAssertEqual(p.destination(for: .page(first), from: second), first)
        XCTAssertNil(p.destination(for: .page(UUID()), from: first))
    }

    func testRemovingPageDeletesOnlyItsZonesAndKeepsLastPage() {
        var p = profile()
        let first = p.pages[0].id, second = p.pages[1].id, surviving = p.zones[1]
        XCTAssertTrue(p.removePage(first))
        XCTAssertEqual(p.zones, [surviving])
        XCTAssertEqual(p.pages.map(\.id), [second])
        XCTAssertFalse(p.removePage(second))
    }

    func testReorderingPagesKeepsZonesAssignedToTheirPage() {
        var p = profile()
        let first = p.pages[0].id, zoneID = p.zones[0].id
        p.pages.swapAt(0, 1)
        XCTAssertEqual(p.zones(on: first).map(\.id), [zoneID])
    }

    func testScriptsOnHiddenPagesAndSwipeDirectionsAreDetected() {
        var p = profile()
        var swipe = Zone.make(.swipe, rect: NormRect(x: 0, y: 0, w: 1, h: 0.2))
        swipe.pageID = p.pages[1].id
        swipe.swipe?.up = [ActionRef("script.shell", ["command": "echo test"])]
        p.zones.append(swipe)
        XCTAssertEqual(ActionCatalog.scriptActions(in: p).map(\.action), ["script.shell"])
    }

    func testHitTestingUsesOnlySelectedPage() {
        let p = profile()
        let e = ZoneEngine(profile: p)
        XCTAssertEqual(e.hitTest(x: 0.5, y: 0.5)?.id, p.zones[0].id)
        XCTAssertTrue(e.setPage(p.pages[1].id))
        XCTAssertEqual(e.hitTest(x: 0.5, y: 0.5)?.id, p.zones[1].id)
    }

    func testPageSwitchCancelsDeferredTapAndIgnoresHeldFingerUntilLift() {
        var p = profile()
        p.zones[0].bindings.longPress = [ActionRef("key.type", ["text": "long"])]
        let e = ZoneEngine(profile: p)
        var events: [EngineEvent] = []
        e.onEvent = { events.append($0) }
        let finger = TouchPoint(id: 1, x: 0.5, y: 0.5)
        e.process(touches: [finger], time: 0)
        e.setPage(p.pages[1].id)
        e.process(touches: [finger], time: 0.1)
        e.tick(time: 1)
        e.process(touches: [], time: 1.1)
        XCTAssertTrue(events.isEmpty)
        e.process(touches: [finger], time: 1.2)
        XCTAssertEqual(events.count, 1)
    }

    func testNavigationDuringTapDoesNotResurrectOldGestureOrFireOtherFinger() {
        let p = profile()
        let e = ZoneEngine(profile: p)
        var events: [EngineEvent] = []
        e.onEvent = { event in events.append(event); e.setPage(p.pages[1].id) }
        let fingers = [TouchPoint(id: 1, x: 0.5, y: 0.5), TouchPoint(id: 2, x: 0.6, y: 0.5)]
        e.process(touches: fingers, time: 0)
        XCTAssertEqual(events.count, 1)
        XCTAssertTrue(e.snapshot.pressed.isEmpty)
        e.process(touches: fingers, time: 0.1)
        XCTAssertEqual(events.count, 1)
        e.onEvent = nil
    }

    func testPageSwitchCancelsAutoRepeat() {
        var p = profile()
        p.zones[0].bindings = Bindings(tap: [ActionRef("input.append", ["char": "1"])], autoRepeat: true)
        let e = ZoneEngine(profile: p)
        var count = 0
        e.onEvent = { _ in count += 1 }
        e.process(touches: [TouchPoint(id: 1, x: 0.5, y: 0.5)], time: 0)
        e.setPage(p.pages[1].id)
        e.tick(time: 10)
        XCTAssertEqual(count, 1)
        XCTAssertFalse(e.needsTick)
    }

    func testNavigationFromLongPressDoesNotResurrectCapturedTouch() {
        var p = profile()
        p.zones[0].bindings = Bindings(longPress: [ActionRef("overlay.nextPage")])
        let e = ZoneEngine(profile: p)
        var count = 0
        e.onEvent = { _ in count += 1; e.setPage(p.pages[1].id) }
        e.process(touches: [TouchPoint(id: 1, x: 0.5, y: 0.5)], time: 0)
        e.tick(time: 1)
        XCTAssertEqual(count, 1)
        XCTAssertTrue(e.snapshot.pressed.isEmpty)
        XCTAssertFalse(e.needsTick)
        e.onEvent = nil
    }

    func testRemovedCurrentPageFallsBackToFirstAndInvalidSwitchDoesNothing() {
        var p = profile()
        let e = ZoneEngine(profile: p)
        e.setPage(p.pages[1].id)
        p.removePage(p.pages[1].id)
        e.setProfile(p)
        XCTAssertEqual(e.pageID, p.pages[0].id)
        XCTAssertFalse(e.setPage(UUID()))
        XCTAssertFalse(e.setPage(e.pageID))
    }

    func testRepeatedPageChangesBeforeNextFrameStillIgnoreHeldFinger() {
        let p = profile()
        let e = ZoneEngine(profile: p)
        var count = 0
        e.onEvent = { _ in count += 1 }
        let finger = TouchPoint(id: 1, x: 0.5, y: 0.5)
        e.process(touches: [finger], time: 0)
        e.setPage(p.pages[1].id)
        e.setPage(p.pages[0].id)
        e.process(touches: [finger], time: 0.1)
        XCTAssertEqual(count, 1)
        e.process(touches: [], time: 0.2)
        e.process(touches: [finger], time: 0.3)
        XCTAssertEqual(count, 2)
    }
}
