import XCTest
import TZCore
@testable import TZPlatform

final class PlatformTests: XCTestCase {
    func testHTTPActionsHaveNoSharedCookieCredentialOrCacheStorage() {
        let config = ActionDispatcher.httpSession.configuration
        XCTAssertNil(config.httpCookieStorage)
        XCTAssertNil(config.urlCredentialStorage)
        XCTAssertNil(config.urlCache)
    }

    func testScriptOutputLimitStillDrainsThePipe() {
        let (output, status) = ScriptRunner.runSync("/usr/bin/printf", ["%0200000d", "1"], timeout: 5)
        XCTAssertEqual(status, 0)
        XCTAssertEqual(output, String(repeating: "0", count: 65_536))
    }

    func testSwipeRoutesThroughDispatcherAndRequiresLiftOnNewPage() {
        let pages = [OverlayPage(name: "First"), OverlayPage(name: "Second")]
        var swipe = Zone.make(.swipe, rect: NormRect(x: 0, y: 0, w: 1, h: 1))
        swipe.pageID = pages[0].id
        var button = Zone.make(.button, rect: swipe.rect)
        button.pageID = pages[1].id
        button.bindings = Bindings(tap: [ActionRef("input.append", ["char": "2"])])
        let profile = Profile(name: "Navigation", zones: [swipe, button], pages: pages)
        let engine = ZoneEngine(profile: profile), dispatcher = ActionDispatcher()
        dispatcher.onPageNavigation = { navigation in
            if let id = profile.destination(for: navigation, from: engine.pageID) { engine.setPage(id) }
        }
        engine.onEvent = { event in if case .fire(let actions, _, _, _) = event { dispatcher.run(actions) } }
        engine.process(touches: [TouchPoint(id: 1, x: 0.6, y: 0.5)], time: 0)
        engine.process(touches: [TouchPoint(id: 1, x: 0.2, y: 0.5)], time: 0.1)
        XCTAssertEqual(engine.pageID, pages[1].id)
        engine.process(touches: [TouchPoint(id: 1, x: 0.3, y: 0.5)], time: 0.2)
        XCTAssertTrue(dispatcher.input.text.isEmpty)
        engine.process(touches: [], time: 0.3)
        engine.process(touches: [TouchPoint(id: 1, x: 0.5, y: 0.5)], time: 0.4)
        XCTAssertEqual(dispatcher.input.text, "2")
        engine.onEvent = nil
    }

    func testPageActionsRouteToNavigationWithoutSystemPermissions() {
        let dispatcher = ActionDispatcher(), id = UUID()
        var requests: [PageNavigation] = []
        dispatcher.onPageNavigation = { requests.append($0) }
        dispatcher.run(ActionRef("overlay.nextPage"))
        dispatcher.run(ActionRef("overlay.previousPage"))
        dispatcher.run(ActionRef("overlay.showPage", ["page": id.uuidString]))
        dispatcher.run(ActionRef("overlay.showPage", ["page": "missing"]))
        XCTAssertEqual(requests, [.next, .previous, .page(id)])
    }

    func testInputBufferLimitAndEditing() {
        let b = InputBuffer()
        b.maxLength = 3
        var changes = 0
        b.onChange = { changes += 1 }
        "12345".forEach { b.append(String($0)) }
        XCTAssertEqual(b.text, "345")
        b.backspace()
        XCTAssertEqual(b.text, "34")
        b.clear()
        XCTAssertEqual(b.text, "")
        b.clear()                       // already empty: no change event
        XCTAssertEqual(changes, 5 + 1 + 1)
    }

    func testWindowSnapGeometry() {
        let screen = CGRect(x: 0, y: 25, width: 1000, height: 775)
        XCTAssertEqual(WindowSnap.rect(for: "left", in: screen), CGRect(x: 0, y: 25, width: 500, height: 775))
        XCTAssertEqual(WindowSnap.rect(for: "right", in: screen), CGRect(x: 500, y: 25, width: 500, height: 775))
        XCTAssertEqual(WindowSnap.rect(for: "maximize", in: screen), screen)
        let q = WindowSnap.rect(for: "bottomRight", in: screen)!
        XCTAssertEqual(q.maxX, screen.maxX); XCTAssertEqual(q.maxY, screen.maxY)
        XCTAssertNil(WindowSnap.rect(for: "nonsense", in: screen))
        // halves never overlap and never leave a gap on odd sizes
        let odd = CGRect(x: 0, y: 0, width: 1001, height: 700)
        let l = WindowSnap.rect(for: "left", in: odd)!, r = WindowSnap.rect(for: "right", in: odd)!
        XCTAssertEqual(l.maxX, r.minX); XCTAssertEqual(r.maxX, odd.maxX)
    }

    func testDispatcherRegistersEveryCatalogAction() {
        let d = ActionDispatcher()
        for spec in ActionCatalog.all {
            XCTAssertNotNil(d.registry[spec.id], "no executor for \(spec.id)")
        }
    }

    func testInputActionsDriveTheBuffer() {
        let d = ActionDispatcher()
        d.run(ActionRef("input.append", ["char": "4"]))
        d.run(ActionRef("input.append", ["char": "2"]))
        XCTAssertEqual(d.input.text, "42")
        d.run(ActionRef("overlay.backspace"))
        XCTAssertEqual(d.input.text, "4")
        d.run(ActionRef("overlay.clearInput"))
        XCTAssertEqual(d.input.text, "")
    }

    func testCustomActionCanBeRegistered() {
        let d = ActionDispatcher()
        var ran = false
        d.register("custom.test") { _, _ in ran = true }
        d.run(ActionRef("custom.test"))
        XCTAssertTrue(ran)
    }

    func testScriptRunnerCapturesOutput() {
        let (out, code) = ScriptRunner.runSync("/bin/zsh", ["-c", "echo $TZ_VALUE"], env: ["TZ_VALUE": "42"])
        XCTAssertEqual(out, "42"); XCTAssertEqual(code, 0)
        XCTAssertEqual(ScriptRunner.format(50), "50")
        XCTAssertEqual(ScriptRunner.format(0.5), "0.500")
    }

    func testScriptRunnerTimeout() {
        let start = Date()
        _ = ScriptRunner.runSync("/bin/sleep", ["5"], timeout: 0.3)
        XCTAssertLessThan(Date().timeIntervalSince(start), 3)
    }

    func testCGFlagsMapping() {
        let f = KeyInjector.cgFlags([.command, .shift])
        XCTAssertTrue(f.contains(.maskCommand)); XCTAssertTrue(f.contains(.maskShift))
        XCTAssertFalse(f.contains(.maskControl))
    }
}
