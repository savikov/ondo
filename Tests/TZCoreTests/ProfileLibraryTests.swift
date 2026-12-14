import XCTest
import TZCore

final class ProfileLibraryTests: XCTestCase {
    let a = Profile(name: "Main"), b = Profile(name: "Work")
    func testRulesOverrideDefaultAndExclusionWins() throws {
        var library = ProfileLibrary(profile: a)
        library.profiles.append(b)
        library.assign("editor", to: b.id)
        XCTAssertEqual(library.target(for: "unknown"), a.id)
        XCTAssertEqual(library.target(for: "editor"), b.id)
        library.excluded.insert("editor")
        XCTAssertNil(library.target(for: "editor"))
        XCTAssertEqual(try ProfileLibrary.decode(library.encode()), library)
    }

    func testDeleteCleansRoutingAndPreservesOneProfile() {
        var library = ProfileLibrary(profile: a)
        library.profiles.append(b)
        library.assign("editor", to: a.id)
        library.remove(a.id)
        XCTAssertTrue(library.apps.isEmpty)
        XCTAssertEqual(library.target(for: "editor"), b.id)
        library.remove(b.id)
        XCTAssertEqual(library.profiles, [b])
    }

    func testRejectDuplicateIDsAndUnknownVersion() throws {
        var library = ProfileLibrary(profile: a)
        library.profiles.append(a)
        XCTAssertThrowsError(try ProfileLibrary.decode(library.encode()))
        library.profiles = [a]
        library.profiles[0].version = 100
        XCTAssertThrowsError(try ProfileLibrary.decode(library.encode()))
    }
}

final class ProfileV3Tests: XCTestCase {
    let rect = NormRect(x: 0, y: 0, w: 1, h: 1)
    func testV2PreservesPagesAndSystemRangeBehavior() throws {
        var slider = Zone.make(.slider, rect: rect)
        slider.slider?.rangeMax = 1
        var p = Profile(name: "Legacy", zones: [slider])
        p.version = 2
        let loaded = try ProfileCodec.decode(ProfileCodec.encode(p))
        XCTAssertEqual(loaded.pages, p.pages)
        XCTAssertEqual(loaded.zones.first?.slider?.mapped(0.7), 70)
        XCTAssertNotEqual(loaded.tuning.sticky, true)
    }

    func testRangeConversionAndClamping() {
        let cfg = SliderConfig(source: .brightness, rangeMin: 80, rangeMax: 20)
        XCTAssertEqual(cfg.mapped(0.25), 65)
        XCTAssertEqual(cfg.position(for: 65), 0.25)
        XCTAssertEqual(cfg.position(for: 0), 1)
        XCTAssertEqual(cfg.position(for: 100), 0)
    }

    func testWidgetAndFeedbackSettingsPersist() throws {
        var label = Zone.make(.label, rect: rect)
        label.labelSize = 24
        label.colorHex = "#08A9BA"
        var status = Zone.make(.status, rect: rect)
        status.status = StatusConfig(source: .keyboard, interval: 3)
        var profile = Profile(name: "Widgets", zones: [label, status])
        profile.tuning.haptic = true
        profile.tuning.sound = true
        profile.tuning.sticky = true
        XCTAssertEqual(try ProfileCodec.decode(ProfileCodec.encode(profile)), profile)
    }

    func testImportedRefreshIntervalAndLabelSizeAreBounded() throws {
        var status = Zone.make(.status, rect: rect)
        status.status?.interval = -1
        var label = Zone.make(.label, rect: rect)
        label.labelSize = 1e20
        let profile = Profile(name: "Widgets", zones: [status, label])
        let loaded = try ProfileCodec.decode(ProfileCodec.encode(profile))
        XCTAssertEqual(loaded.zones[0].status?.interval, 0.5)
        XCTAssertEqual(loaded.zones[1].labelSize, 96)
    }
}
