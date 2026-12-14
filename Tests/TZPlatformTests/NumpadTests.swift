import XCTest
import TZCore
import TZPlatform

final class NumpadTests: XCTestCase {
    func testDirectSendsEachKeyOnTouchDownWithoutFillingTheBuffer() throws {
        let profile = Templates.defaultProfile()
        let grid = try XCTUnwrap(profile.zones.first { $0.kind == .grid })
        let engine = ZoneEngine(profile: profile)
        var fired: [ActionRef] = []
        engine.onEvent = { if case .fire(let actions, _, _, _) = $0 { fired += actions } }

        for (i, label) in ["7", "8", "9", "4", "5", "6", "1", "2", "3", "⌫", "0", "."].enumerated() {
            let x = grid.rect.x + (Double(i % 3) + 0.5) * grid.rect.w / 3
            let y = grid.rect.y + (Double(i / 3) + 0.5) * grid.rect.h / 4
            engine.process(touches: [TouchPoint(id: i, x: x, y: y)], time: Double(i))
            XCTAssertEqual(fired.count, 1)
            let action = try XCTUnwrap(fired.first)
            if label == "⌫" {
                XCTAssertEqual(action.action, "key.press")
                XCTAssertEqual(KeyCombo.parse(action.string("combo"))?.keyCode, 51)
            } else {
                XCTAssertEqual(action.action, "key.type")
                XCTAssertEqual(action.string("text"), label)
            }
            fired.removeAll()
            engine.process(touches: [], time: Double(i) + 0.01)
            XCTAssertTrue(fired.isEmpty)
        }
        XCTAssertNil(profile.inputConfig)
        XCTAssertEqual(grid.grid?.cells.filter { $0.bindings.autoRepeat }.map(\.label), ["⌫"])
    }

    func testBufferedKeepsDigitsAndBackspaceLocalAfterProfileRoundTrip() throws {
        let zones = try XCTUnwrap(Templates.template(id: "numpad-buffered")).zones()
        let profile = try ProfileCodec.decode(ProfileCodec.encode(Profile(name: "Buffered", zones: zones)))
        let grid = try XCTUnwrap(profile.zones.first { $0.kind == .grid })
        let field = try XCTUnwrap(profile.zones.first { $0.kind == .input })
        XCTAssertEqual(field.rect.x, grid.rect.x)
        XCTAssertLessThanOrEqual(field.rect.maxY, grid.rect.y)
        XCTAssertEqual(profile.inputConfig?.onExit, .type)
        XCTAssertEqual(profile.inputConfig?.clearOnExit, true)
        let cells = try XCTUnwrap(grid.grid?.cells)
        let dispatcher = ActionDispatcher()
        for i in [6, 7, 2, 11, 4, 9, 5] {
            let actions = cells[i].bindings.tap
            guard actions.map(\.action) == [i == 9 ? "overlay.backspace" : "input.append"] else {
                return XCTFail("Buffered keys must only edit the local input")
            }
            dispatcher.run(actions)
        }
        XCTAssertEqual(dispatcher.input.text, "129.6")
    }
}
