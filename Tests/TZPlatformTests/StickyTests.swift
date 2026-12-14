import XCTest
import CoreGraphics
@testable import TZPlatform

final class StickyTests: XCTestCase {
    let mode = ModeController()
    var time = 0.0
    override func setUp() {
        mode.sticky = true
        mode.now = { [weak self] in self?.time ?? 0 }
    }
    override func tearDown() { mode.stop() }
    func press() {
        let event = CGEvent(source: nil)!
        for flags: CGEventFlags in [[.maskSecondaryFn, .maskControl], [.maskSecondaryFn, .maskControl], []] {
            event.flags = flags
            _ = mode.handle(type: .flagsChanged, event: event)
        }
        time += 0.12
    }
    func testOnlyDoublePressToggles() {
        press(); XCTAssertFalse(mode.isArmed)
        time += 1
        press(); XCTAssertFalse(mode.isArmed)
        press(); XCTAssertTrue(mode.isArmed)
        press(); XCTAssertTrue(mode.isArmed)
        press(); XCTAssertFalse(mode.isArmed)
    }
    func testEscapeAndSuspensionResetSticky() {
        press(); press()
        let esc = CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true)!
        XCTAssertNil(mode.handle(type: .keyDown, event: esc))
        XCTAssertFalse(mode.isArmed)
        press(); press()
        XCTAssertTrue(mode.isArmed)
        mode.isSuspended = true
        press(); press()
        XCTAssertFalse(mode.isArmed)
    }
}

extension StickyTests {
    func testStickyWithKeyDoesNotCountAutoRepeat() {
        mode.activation = .init(modifiers: [.control], keyCode: 0)
        func key(_ down: Bool, repeated: Bool = false) {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)!
            event.flags = .maskControl
            event.setIntegerValueField(.keyboardEventAutorepeat, value: repeated ? 1 : 0)
            XCTAssertNil(mode.handle(type: down ? .keyDown : .keyUp, event: event))
        }
        key(true); key(true, repeated: true); key(false)
        XCTAssertFalse(mode.isArmed)
        key(true); key(false)
        XCTAssertTrue(mode.isArmed)
    }
    func testSuspendForgetsFirstPress() {
        press()
        mode.isSuspended = true
        mode.isSuspended = false
        press()
        XCTAssertFalse(mode.isArmed)
    }
}
