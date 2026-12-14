import XCTest
@testable import TZCore

final class SliderAppearanceTests: XCTestCase {
    func testNumpadHasIndependentTracksAndTwelveReachableKeys() throws {
        let profile = Templates.defaultProfile()
        let engine = ZoneEngine(profile: profile)
        let tracks = profile.zones.filter { $0.kind == .slider }
        XCTAssertEqual(tracks.map { $0.slider?.orientation }, [.horizontal, .horizontal])
        XCTAssertEqual(engine.hitTest(x: 0.25, y: 0.25)?.slider?.source, .volume)
        XCTAssertEqual(engine.hitTest(x: 0.25, y: 0.75)?.slider?.source, .brightness)
        let grid = try XCTUnwrap(profile.zones.first { $0.kind == .grid })
        XCTAssertNil(profile.inputConfig)
        XCTAssertFalse(profile.zones.contains { $0.kind == .input })
        XCTAssertEqual(grid.rect.y, tracks[0].rect.y)
        XCTAssertEqual(grid.rect.maxY, tracks[1].rect.maxY, accuracy: 1e-8)
        for i in 0..<12 {
            let x = grid.rect.x + (Double(i % 3) + 0.5) * grid.rect.w / 3
            let y = grid.rect.y + (Double(i / 3) + 0.5) * grid.rect.h / 4
            XCTAssertEqual(engine.hitTest(x: x, y: y)?.id, grid.id)
            XCTAssertEqual(ZoneEngine.cellIndex(in: grid, x: x, y: y), i)
        }
    }

    func testMediaAndWindowsTemplateKeepsTransportAndWindowTargetsSeparate() throws {
        let zones = try XCTUnwrap(Templates.template(id: "media-windows")).zones()
        let engine = ZoneEngine(profile: Profile(name: "Media", zones: zones))
        XCTAssertEqual(zones.compactMap { $0.slider?.orientation }, [.vertical, .vertical])
        XCTAssertEqual(zones.compactMap { $0.status?.source }, [.track])
        let transport = [0.59, 0.73, 0.88].map { engine.hitTest(x: $0, y: 0.41)?.bindings.tap.first?.action }
        XCTAssertEqual(transport, ["media.previous", "media.playPause", "media.next"])
        for (x, y, pos) in [(0.61, 0.68, "left"), (0.86, 0.68, "right"),
                            (0.61, 0.87, "center"), (0.86, 0.87, "maximize")] {
            XCTAssertEqual(engine.hitTest(x: x, y: y)?.bindings.tap.first?.params["position"], pos)
        }
    }

    func testExistingSliderDefaultsToWaveWithoutChangingItsAxis() throws {
        let data = Data(#"{"source":"brightness","orientation":"horizontal","rangeMin":80,"rangeMax":20,"setCommand":"","getCommand":"","showValue":false}"#.utf8)
        let slider = try JSONDecoder().decode(SliderConfig.self, from: data)
        XCTAssertEqual(slider.appearance, .wave)
        XCTAssertEqual(slider.orientation, .horizontal)
        XCTAssertEqual(slider.mapped(0.25), 65)
        XCTAssertFalse(slider.showValue)
    }

    func testTwoStylesOnOnePageSurviveExport() throws {
        var zones = try XCTUnwrap(Templates.template(id: "volume-brightness")).zones()
        zones[0].slider?.appearance = .tide
        zones[1].slider?.appearance = .wave
        let profile = Profile(name: "Pair", zones: zones)
        let restored = try ProfileCodec.decode(ProfileCodec.encode(profile))
        XCTAssertEqual(restored, profile)
        XCTAssertEqual(restored.zones.map { $0.slider?.appearance }, [.tide, .wave])
    }

    func testAppearanceDoesNotChangePhysicalDirection() {
        for style in [SliderAppearance.tide, .wave] {
            var zone = Zone.make(.slider, rect: NormRect(x: 0.1, y: 0.2, w: 0.8, h: 0.6))
            zone.slider?.appearance = style
            XCTAssertEqual(ZoneEngine.sliderValue(in: zone, x: 0.3, y: 0.35), 0.75, accuracy: 1e-8)
            zone.slider?.orientation = .horizontal
            XCTAssertEqual(ZoneEngine.sliderValue(in: zone, x: 0.3, y: 0.35), 0.25, accuracy: 1e-8)
        }
    }

    func testCompactTemplateHasIndependentHorizontalTracks() throws {
        let pair = try XCTUnwrap(Templates.template(id: "compact-sliders")).zones()
        XCTAssertEqual(pair.map { $0.slider?.orientation }, [.horizontal, .horizontal])
        XCTAssertEqual(pair.map { $0.slider?.source }, [.volume, .brightness])
        let engine = ZoneEngine(profile: Profile(name: "Compact", zones: pair))
        engine.process(touches: [TouchPoint(id: 1, x: 0.3, y: 0.25), TouchPoint(id: 2, x: 0.7, y: 0.75)], time: 0)
        for (i, x) in [0.3, 0.7].enumerated() {
            let zone = pair[i]
            XCTAssertEqual(try XCTUnwrap(engine.snapshot.sliderValues[zone.id]), (x - zone.rect.x) / zone.rect.w, accuracy: 1e-8)
        }
    }
}
