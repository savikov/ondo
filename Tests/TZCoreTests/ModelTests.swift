import XCTest
@testable import TZCore

final class ModelTests: XCTestCase {
    func testImportReviewCoversExternalActionsAndScriptsWithoutRepeatingThem() {
        var zone = Zone.make(.button, rect: NormRect(x: 0, y: 0, w: 1, h: 1))
        zone.bindings.tap = ["app.open", "app.launch", "key.press", "key.type", "key.sequence",
                             "script.http", "overlay.clearInput"].map { ActionRef($0) }
        let profile = Profile(name: "Review", zones: [zone])
        let review = ActionCatalog.actionsForImportReview(in: profile)
        XCTAssertEqual(review.map(\.action).sorted(), zone.bindings.tap.dropLast().map(\.action).sorted())
    }

    func testProfileRoundTrip() throws {
        let p = Templates.defaultProfile()
        let data = try ProfileCodec.encode(p)
        let back = try ProfileCodec.decode(data)
        XCTAssertEqual(p, back)
    }

    func testNewerProfileVersionIsRejected() throws {
        var p = Templates.defaultProfile()
        p.version = 99
        let data = try JSONEncoder().encode(p)
        XCTAssertThrowsError(try ProfileCodec.decode(data))
    }

    func testKeyComboParsing() {
        let c = KeyCombo.parse("cmd+shift+4")
        XCTAssertEqual(c?.keyCode, 21)
        XCTAssertEqual(c?.modifiers, [.command, .shift])
        XCTAssertEqual(KeyCombo.parse("left")?.keyCode, 123)
        XCTAssertEqual(KeyCombo.parse("Ctrl+Option+F5")?.modifiers, [.control, .option])
        XCTAssertNil(KeyCombo.parse("cmd+"))
        XCTAssertNil(KeyCombo.parse("banana"))
    }

    func testModifierSetCodable() throws {
        let m: ModifierSet = [.function, .control]
        let data = try JSONEncoder().encode(m)
        XCTAssertEqual(String(data: data, encoding: .utf8), "[\"control\",\"fn\"]")
        XCTAssertEqual(try JSONDecoder().decode(ModifierSet.self, from: data), m)
    }

    func testGridResizeKeepsExistingCells() {
        var g = GridConfig(rows: 2, cols: 2, cells: (0..<4).map { GridCell(label: "\($0)") })
        g.resize(rows: 3, cols: 3)
        XCTAssertEqual(g.cells.count, 9)
        XCTAssertEqual(g.cells[0].label, "0")
        XCTAssertEqual(g.cells[1].label, "1")
        XCTAssertEqual(g.cells[3].label, "2")   // second row, first column
        XCTAssertEqual(g.cells[2].label, "")    // new column
    }

    func testRectSnappingAndClamping() {
        let r = NormRect(x: 0.51, y: 0.49, w: 0.2, h: 0.2).snapped(to: 0.1)
        XCTAssertEqual(r.x, 0.5, accuracy: 1e-9)
        XCTAssertEqual(r.y, 0.5, accuracy: 1e-9)
        let c = NormRect(x: 0.9, y: 0.9, w: 0.5, h: 0.5).clamped()
        XCTAssertLessThanOrEqual(c.maxX, 1.0000001)
        XCTAssertLessThanOrEqual(c.maxY, 1.0000001)
    }

    func testAllTemplatesAreValid() {
        for t in Templates.all {
            let zones = t.zones()
            XCTAssertFalse(zones.isEmpty, t.id)
            for z in zones {
                XCTAssertGreaterThanOrEqual(z.rect.x, 0, t.id)
                XCTAssertLessThanOrEqual(z.rect.maxX, 1.0001, t.id)
                XCTAssertLessThanOrEqual(z.rect.maxY, 1.0001, t.id)
            }
            // Every action used must exist in the catalog.
            let profile = Profile(name: t.id, zones: zones)
            for a in profile.allActions { XCTAssertNotNil(ActionCatalog.spec(for: a.action), "\(t.id): \(a.action)") }
        }
    }

    func testCatalogIDsAreUnique() {
        let ids = ActionCatalog.all.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)
    }

    func testScriptActionsDetectedForImportConfirmation() {
        var p = Profile(name: "x")
        var z = Zone.make(.button, rect: NormRect(x: 0, y: 0, w: 0.5, h: 0.5))
        z.bindings = Bindings(tap: [ActionRef("script.shell", ["command": "rm -rf /tmp/x"]), ActionRef("key.press", ["combo": "a"])])
        p.zones = [z]
        XCTAssertEqual(ActionCatalog.scriptActions(in: p).count, 1)
    }

    func testActivationComboValidity() {
        XCTAssertTrue(ActivationCombo.default.isValid)
        XCTAssertFalse(ActivationCombo(modifiers: []).isValid)
    }
}

final class KeyNameTests: XCTestCase {
    func testCanonicalNamesRoundTripAndAreUnique() {
        XCTAssertEqual(KeyCodes.canonical.count, Set(KeyCodes.canonical.values).count, "one name per key code")
        for (name, code) in KeyCodes.canonical {
            XCTAssertEqual(KeyCodes.name(for: code), name)
            XCTAssertEqual(KeyCodes.code(for: name), code)
        }
        XCTAssertEqual(KeyCodes.code(for: "arrowleft"), 123)
        XCTAssertEqual(KeyCodes.name(for: 123), "left")
    }
}
