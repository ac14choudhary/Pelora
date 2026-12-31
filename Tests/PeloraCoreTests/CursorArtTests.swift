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
            if ![.ring, .dot, .touch].contains(glyph) {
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
        XCTAssertEqual(CursorGlyph.allCases.count, 13)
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
        XCTAssertFalse(finish.freezeCursorAtEnd)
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

    func testPointerDesignsAndSizesSurviveSaving() throws {
        XCTAssertEqual(CursorStyle().size, 1.35)
        for size in [CursorStyle.sizeRange.lowerBound, CursorStyle.sizeRange.upperBound] {
            for glyph in CursorGlyph.allCases {
                var doc = ProjectDocument(name: "Demo")
                doc.finish = FilmFinish(cursorGlyph: glyph, freezeCursorAtEnd: true, autoCursorKind: false)
                doc.cursorStyle.size = size
                let saved = try ProjectDocument.decode(ProjectDocument.encode(doc))
                XCTAssertEqual(saved.resolvedFinish.cursorGlyph, glyph)
                XCTAssertFalse(saved.resolvedFinish.autoCursorKind)
                XCTAssertTrue(saved.resolvedFinish.freezeCursorAtEnd)
                XCTAssertEqual(saved.cursorStyle.size, size)
            }
        }
    }

    func testNewDesignsPointAtTheirTipsOrCenters() {
        for glyph: CursorGlyph in [.pen, .dart] {
            XCTAssertEqual(CursorArt.outline(for: glyph).first, CursorArt.hotspot(for: glyph))
        }
        for glyph: CursorGlyph in [.touch, .precision, .crosshair, .textBeam] {
            XCTAssertEqual(CursorArt.hotspot(for: glyph), Vec2(x: 0.5, y: 0.5))
        }
        XCTAssertNotEqual(CursorArt.path(for: CursorGlyph.precision), CursorArt.path(for: CursorGlyph.crosshair))
    }

    func testFreezeUsesTheEditedClipsClock() {
        let clip = Clip(takeID: UUID(), sourceStart: 1.0, sourceEnd: 5.0, speed: 2.0)
        XCTAssertEqual(CursorSmoother.freezeTime(for: clip), 4)
        var short = clip
        short.sourceStart = 4.8
        XCTAssertEqual(CursorSmoother.freezeTime(for: short), 4.8)
    }

    func testHoldingPointerSkipsLaterMovementAndStopClicks() {
        let start = Vec2(x: 0.2, y: 0.4)
        let stop = Vec2(x: 0.9, y: 0.9)
        let track = CursorTrack(samples: [
            CursorSample(time: 0, position: start),
            CursorSample(time: 1.5, position: start),
            CursorSample(time: 1.6, position: stop)
        ], clicks: [
            ClickEvent(time: 1.49, position: start, button: .left, isDown: true),
            ClickEvent(time: 1.99, position: stop, button: .left, isDown: true)
        ])
        let style = CursorStyle(hideWhenIdle: false)
        let hold = CursorSmoother.render(track: track, style: style, at: 2, freezeAfter: 1.5)
        XCTAssertEqual(hold.position.x, start.x, accuracy: 0.0001)
        XCTAssertEqual(hold.velocity, .zero)
        XCTAssertEqual(hold.clickPulse, 0)
        XCTAssertGreaterThan(CursorSmoother.render(track: track, style: style, at: 1.55, freezeAfter: 1.5).clickPulse, 0)
        XCTAssertGreaterThan(CursorSmoother.render(track: track, style: style, at: 2).clickPulse, 0)
    }
}
