import XCTest
@testable import PeloraCore

final class MotionBackgroundTests: XCTestCase {
    func testOldBackgroundWithoutMotionStillLoads() throws {
        let style = BackgroundStyle(generatedID: "linen")
        let data = try JSONEncoder().encode(style)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("motion"))
        XCTAssertEqual(try JSONDecoder().decode(BackgroundStyle.self, from: data), style)
    }

    func testEveryPresetSurvivesSavingAndSwitchingBackToGallery() throws {
        XCTAssertEqual(MotionFamily.allCases.flatMap(\.presets), MotionPreset.allCases)
        for preset in MotionPreset.allCases {
            XCTAssertTrue(preset.family.presets.contains(preset))
            let motion = MotionBackground(preset: preset, speed: 1.25)
            var style = BackgroundStyle(kind: .motion, motion: motion)
            let active = try JSONEncoder().encode(style)
            XCTAssertEqual(try JSONDecoder().decode(BackgroundStyle.self, from: active), style)
            style.kind = .generated
            let saved = try JSONEncoder().encode(style)
            XCTAssertEqual(try JSONDecoder().decode(BackgroundStyle.self, from: saved).motion, motion)
        }
    }

    func testOriginalMotionNamesAndSpeedsStillDecode() throws {
        let originals = ["drift", "current", "eddy", "diffusion", "ribbons", "symbols", "daisies", "poppies", "night"]
        for name in originals {
            let json = #"{"preset":"\#(name)","speed":0.75}"#
            let decoded = try JSONDecoder().decode(MotionBackground.self, from: Data(json.utf8))
            XCTAssertEqual(decoded.preset.rawValue, name)
            XCTAssertEqual(decoded.phase(at: 4), 3)
        }
    }

    func testAllCollectionsHaveDistinctChoices() {
        for collection in MotionFamily.allCases {
            XCTAssertGreaterThanOrEqual(Set(collection.presets).count, 3)
        }
        XCTAssertEqual(MotionFamily.dither.presets.first, .drift)
        XCTAssertEqual(MotionFamily.ascii.presets.first, .diffusion)
        XCTAssertEqual(MotionFamily.meadow.presets.first, .daisies)
    }

    func testSpeedScalesFilmTimeAndZeroFreezesIt() {
        XCTAssertEqual(MotionBackground(speed: 0.5).phase(at: 7), 3.5)
        XCTAssertEqual(MotionBackground(speed: 1).phase(at: 7), 7)
        XCTAssertEqual(MotionBackground(speed: 2).phase(at: 7), 14)
        XCTAssertEqual(MotionBackground(speed: 0).phase(at: 7), 0)
        XCTAssertEqual(MotionBackground(speed: -1).phase(at: 7), 0)
        XCTAssertEqual(MotionBackground(speed: 100).phase(at: 7), 14)
    }
}
