import XCTest
@testable import PeloraCore

final class CursorArtTests: XCTestCase {
    func testEveryGlyphHasAHotspotInsideTheUnitSquare() {
        for glyph in CursorGlyph.allCases {
            let hotspot = CursorArt.hotspot(for: glyph)
            XCTAssertGreaterThanOrEqual(hotspot.x, 0)
            XCTAssertLessThanOrEqual(hotspot.x, 1)
            XCTAssertGreaterThanOrEqual(hotspot.y, 0)
            XCTAssertLessThanOrEqual(hotspot.y, 1)
            if glyph != .ring && glyph != .dot {
                XCTAssertFalse(CursorArt.outline(for: glyph).isEmpty, glyph.rawValue)
            }
        }
    }

    func testArrowHotspotSitsOnTheTip() {
        XCTAssertEqual(CursorArt.hotspot(for: CursorGlyph.arrow).x, 0, accuracy: 0.0001)
        XCTAssertEqual(CursorArt.hotspot(for: CursorGlyph.arrow).y, 0, accuracy: 0.0001)
        XCTAssertEqual(CursorArt.outline(for: CursorGlyph.arrow).first, Vec2(x: 0, y: 0))
    }

    func testSystemKindsHaveOutlinesAndCenteredHotspotsWhereNeeded() {
        XCTAssertFalse(CursorArt.outline(for: CursorKind.ibeam).isEmpty)
        XCTAssertEqual(CursorArt.hotspot(for: CursorKind.ibeam).x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(CursorArt.hotspot(for: CursorKind.crosshair).y, 0.5, accuracy: 0.0001)
        XCTAssertEqual(CursorArt.hotspot(for: CursorKind.pointingHand).x, 0.42, accuracy: 0.0001)
        XCTAssertEqual(CursorArt.hotspot(for: CursorGlyph.pointer).y, 0.02, accuracy: 0.0001)
    }

    func testRoundedArrowAndHandUseCurves() {
        XCTAssertTrue(CursorArt.usesCurves(.roundedArrow))
        XCTAssertTrue(CursorArt.usesCurves(.pointer))
        XCTAssertFalse(CursorArt.usesCurves(.arrow))
        XCTAssertFalse(CursorArt.outline(for: CursorGlyph.roundedArrow).isEmpty)
        XCTAssertFalse(CursorArt.outline(for: CursorKind.openHand).isEmpty)
        XCTAssertFalse(CursorArt.outline(for: CursorKind.closedHand).isEmpty)
    }

    func testSmoothingPresetsCoverTheGlideRange() {
        XCTAssertEqual(SmoothingPreset.raw.amount, 0, accuracy: 0.0001)
        XCTAssertEqual(SmoothingPreset.glide.amount, 0.62, accuracy: 0.0001)
        XCTAssertEqual(SmoothingPreset.silk.amount, 0.88, accuracy: 0.0001)
        XCTAssertEqual(CursorGlyph.allCases.count, 7)
        XCTAssertEqual(ClickMark.allCases.count, 4)
    }

    func testOlderCursorStyleWithoutClickDurationStillOpens() throws {
        let data = Data(#"{"smoothing":0.4,"size":1.2,"hideWhenIdle":true,"idleDelay":1.1,"clickHighlight":true,"motionBlur":false,"hidden":false}"#.utf8)
        let style = try JSONDecoder().decode(CursorStyle.self, from: data)
        XCTAssertEqual(style.smoothing, 0.4, accuracy: 0.0001)
        XCTAssertEqual(style.clickDuration, 0.38, accuracy: 0.0001)
    }

    func testOlderCursorSampleWithoutKindStillOpens() throws {
        let data = Data(#"{"time":0.4,"position":{"x":0.2,"y":0.3},"leftDown":false,"rightDown":false}"#.utf8)
        let sample = try JSONDecoder().decode(CursorSample.self, from: data)
        XCTAssertNil(sample.kind)
        XCTAssertEqual(sample.position.x, 0.2, accuracy: 0.0001)
    }

    func testSampleKeepsTheRecordedPointerKind() {
        let track = CursorTrack(samples: [
            CursorSample(time: 0, position: Vec2(x: 0.2, y: 0.2), kind: .arrow),
            CursorSample(time: 1, position: Vec2(x: 0.4, y: 0.4), kind: .ibeam)
        ])
        XCTAssertEqual(track.sample(at: 0.2).kind, .arrow)
        XCTAssertEqual(track.sample(at: 0.8).kind, .ibeam)
    }

    func testFinishFillsNewCursorKeys() throws {
        let data = Data(#"{"loopCursor":true}"#.utf8)
        let finish = try JSONDecoder().decode(FilmFinish.self, from: data)
        XCTAssertTrue(finish.cursorShadow)
        XCTAssertEqual(finish.trailLength, 3)
        XCTAssertFalse(finish.cursorSpotlight)
        XCTAssertTrue(finish.autoCursorKind)
        XCTAssertEqual(finish.cursorPaint, .filled)
        XCTAssertTrue(finish.cursorPress)
    }

    func testNewGlyphsRoundTrip() throws {
        var finish = FilmFinish.standard
        finish.cursorGlyph = .roundedArrow
        finish.clickMark = .spotlight
        finish.cursorSpotlight = true
        finish.trailLength = 6
        let data = try JSONEncoder().encode(finish)
        let decoded = try JSONDecoder().decode(FilmFinish.self, from: data)
        XCTAssertEqual(decoded.cursorGlyph, .roundedArrow)
        XCTAssertEqual(decoded.clickMark, .spotlight)
        XCTAssertTrue(decoded.cursorSpotlight)
        XCTAssertEqual(decoded.trailLength, 6)
    }
}
