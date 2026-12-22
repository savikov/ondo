import XCTest
import TZPlatform

final class StatusMenuPlacementTests: XCTestCase {
    let screen = CGRect(x: -1920, y: 80, width: 1920, height: 1050)

    func testCentersUnderButtonOnSecondaryScreen() {
        let button = CGRect(x: -545, y: 1130, width: 36, height: 30)
        for height: CGFloat in [230, 330] {
            let frame = StatusMenuPlacement.frame(button: button, visible: screen, height: height)
            XCTAssertEqual(frame.midX, button.midX)
            XCTAssertEqual(frame.maxY, button.minY - 6)
        }
    }

    func testStaysInsideVisibleEdgesWhenMenuBarIsHidden() {
        for x: CGFloat in [-1920, -36] {
            let button = CGRect(x: x, y: 1100, width: 36, height: 30)
            let frame = StatusMenuPlacement.frame(button: button, visible: screen, height: 252)
            XCTAssertTrue(screen.insetBy(dx: 8, dy: 0).contains(frame))
            XCTAssertEqual(frame.maxY, button.minY - 6)
        }
    }
}
