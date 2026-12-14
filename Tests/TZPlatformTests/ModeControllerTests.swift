import XCTest
import CoreGraphics
import TZCore
@testable import TZPlatform

final class ModeControllerTests: XCTestCase {
    private func flags(_ flags: CGEventFlags, to mode: ModeController) {
        let event = CGEvent(source: nil)!
        event.flags = flags
        _ = mode.handle(type: .flagsChanged, event: event)
    }

    func testSettingsSuspensionPreventsArmingAndLeavesPointerEventsAlone() {
        let mode = ModeController()
        defer { mode.stop() }
        mode.isSuspended = true
        flags([], to: mode)
        flags([.maskSecondaryFn, .maskControl], to: mode)
        XCTAssertFalse(mode.isArmed)
        let move = CGEvent(source: nil)!
        XCTAssertNotNil(mode.handle(type: .mouseMoved, event: move))
        let scroll = CGEvent(source: nil)!
        XCTAssertNotNil(mode.handle(type: .scrollWheel, event: scroll))
        mode.isSuspended = false
        flags([], to: mode)
        flags([.maskSecondaryFn, .maskControl], to: mode)
        XCTAssertTrue(mode.isArmed)
    }

    func testOpeningSettingsCancelsActiveModeWithoutCommittingInput() {
        let mode = ModeController()
        defer { mode.stop() }
        var cancelled = false
        mode.onDisarm = { reason in cancelled = reason == .cancelled }
        flags([.maskSecondaryFn, .maskControl], to: mode)
        XCTAssertTrue(mode.isArmed)
        mode.isSuspended = true
        XCTAssertFalse(mode.isArmed)
        XCTAssertTrue(cancelled)
    }

    func testChangingActivationWhileSuspendedDoesNotArm() {
        let mode = ModeController()
        defer { mode.stop() }
        mode.isSuspended = true
        mode.activation = ActivationCombo(modifiers: [])
        flags([.maskSecondaryFn, .maskControl], to: mode)
        mode.activation = .default
        XCTAssertFalse(mode.isArmed)
    }
}
