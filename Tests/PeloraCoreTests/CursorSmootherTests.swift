import XCTest
@testable import PeloraCore

final class CursorSmootherTests: XCTestCase {
    func testSmoothingLagsBehindASuddenMove() {
        let track = CursorTrack(samples: [
            CursorSample(time: 0, position: Vec2(x: 0.1, y: 0.1)),
            CursorSample(time: 0.2, position: Vec2(x: 0.1, y: 0.1)),
            CursorSample(time: 0.21, position: Vec2(x: 0.8, y: 0.8)),
            CursorSample(time: 0.4, position: Vec2(x: 0.8, y: 0.8))
        ])
        let style = CursorStyle(smoothing: 1, hideWhenIdle: false)
        let rendered = CursorSmoother.render(track: track, style: style, at: 0.24)
        let raw = track.sample(at: 0.24).position
        XCTAssertLessThan(rendered.position.distance(to: Vec2(x: 0.1, y: 0.1)), raw.distance(to: Vec2(x: 0.1, y: 0.1)))
    }

    func testClickPullsCursorOntoTheRecordedPoint() {
        let click = Vec2(x: 0.62, y: 0.41)
        let track = CursorTrack(
            samples: [
                CursorSample(time: 0, position: Vec2(x: 0.2, y: 0.2)),
                CursorSample(time: 1.0, position: click),
                CursorSample(time: 1.2, position: click)
            ],
            clicks: [
                ClickEvent(time: 1.0, position: click, button: .left, isDown: true)
            ]
        )
        let rendered = CursorSmoother.render(
            track: track,
            style: CursorStyle(smoothing: 0.9, hideWhenIdle: false),
            at: 1.0
        )
        XCTAssertLessThan(rendered.position.distance(to: click), 0.04)
        XCTAssertGreaterThan(rendered.clickPulse, 0.9)
    }

    func testIdleCursorFadesOut() {
        let track = CursorTrack(samples: [
            CursorSample(time: 0, position: Vec2(x: 0.4, y: 0.4)),
            CursorSample(time: 3, position: Vec2(x: 0.4, y: 0.4))
        ])
        let style = CursorStyle(hideWhenIdle: true, idleDelay: 1.0)
        let opacity = CursorSmoother.idleOpacity(track: track, style: style, at: 2.6)
        XCTAssertLessThan(opacity, 0.2)
    }

    func testHiddenCursorHasZeroOpacity() {
        let track = CursorTrack(samples: [
            CursorSample(time: 0, position: Vec2(x: 0.5, y: 0.5))
        ])
        let rendered = CursorSmoother.render(
            track: track,
            style: CursorStyle(hidden: true),
            at: 0
        )
        XCTAssertEqual(rendered.opacity, 0)
    }

    func testRestingCursorHoldsStill() {
        let point = Vec2(x: 0.42, y: 0.37)
        let track = CursorTrack(samples: [
            CursorSample(time: 0, position: point),
            CursorSample(time: 1.2, position: point)
        ])
        let style = CursorStyle(smoothing: 0.8, hideWhenIdle: false)
        let first = CursorSmoother.render(track: track, style: style, at: 0.9)
        let second = CursorSmoother.render(track: track, style: style, at: 1.05)
        XCTAssertEqual(first.position.x, point.x, accuracy: 0.0008)
        XCTAssertEqual(second.position.distance(to: first.position), 0, accuracy: 0.0004)
        XCTAssertEqual(second.velocity.length, 0, accuracy: 0.0001)
    }

    func testLongerClickDurationKeepsThePulseAlive() {
        let track = CursorTrack(
            samples: [CursorSample(time: 0, position: Vec2(x: 0.3, y: 0.3))],
            clicks: [ClickEvent(time: 0.1, position: Vec2(x: 0.3, y: 0.3), button: .left, isDown: true)]
        )
        let short = CursorSmoother.render(track: track, style: CursorStyle(hideWhenIdle: false, clickDuration: 0.2), at: 0.4)
        let long = CursorSmoother.render(track: track, style: CursorStyle(hideWhenIdle: false, clickDuration: 0.8), at: 0.4)
        XCTAssertEqual(short.clickPulse, 0, accuracy: 0.0001)
        XCTAssertGreaterThan(long.clickPulse, 0.2)
    }

    func testIdleDelayKeepsThePointerVisibleUntilTheDelayPasses() {
        let track = CursorTrack(samples: [
            CursorSample(time: 0, position: Vec2(x: 0.4, y: 0.4)),
            CursorSample(time: 3, position: Vec2(x: 0.4, y: 0.4))
        ])
        let style = CursorStyle(hideWhenIdle: true, idleDelay: 2.0)
        XCTAssertEqual(CursorSmoother.idleOpacity(track: track, style: style, at: 1.2), 1, accuracy: 0.0001)
        XCTAssertLessThan(CursorSmoother.idleOpacity(track: track, style: style, at: 2.6), 0.2)
    }

    func testFailedTrackingDoesNotLeaveAFrozenArrow() {
        let initial = CursorSample(time: 0.29, position: Vec2(x: 0.6, y: 0.8))
        XCTAssertFalse(CursorTrack().hasPointerTrack)
        XCTAssertFalse(CursorTrack(samples: [initial]).hasPointerTrack)
        let click = ClickEvent(time: 0.3, position: initial.position, button: .left, isDown: true)
        XCTAssertTrue(CursorTrack(samples: [initial], clicks: [click]).hasPointerTrack)
    }

    func testNoLagDuringConstantMotionAndRawDrag() {
        let samples = (0...120).map { index in
            let t = Double(index) / 120
            return CursorSample(time: t, position: Vec2(x: t, y: 0.5))
        }
        let track = CursorTrack(samples: samples)
        for smooth in [0.0, 0.35, 0.62, 1.0] {
            let result = CursorSmoother.render(track: track, style: CursorStyle(smoothing: smooth), at: 0.5)
            XCTAssertEqual(result.position.x, 0.5, accuracy: 0.00001)
        }
        var drag = track
        drag.samples[60].leftDown = true
        drag.samples[60].position.x = 0.9
        XCTAssertEqual(CursorSmoother.render(track: drag, style: CursorStyle(), at: 0.5).position.x, 0.9)
        drag.samples[60].leftDown = false
        XCTAssertEqual(CursorSmoother.render(track: drag, style: CursorStyle(smoothing: 0), at: 0.5).position.x, 0.9)
    }

    func testOutsidePointerHiddenThroughCropAndRoundTrip() throws {
        let track = CursorTrack(samples: [
            CursorSample(time: 0, position: .zero, outsideCapture: true),
            CursorSample(time: 1, position: Vec2(x: 0.5, y: 0.5))
        ])
        let decoded = try JSONDecoder().decode(CursorTrack.self, from: JSONEncoder().encode(track))
        let cropped = CropMath.remap(decoded, crop: Rect2(x: 0, y: 0, width: 0.8, height: 1))
        XCTAssertEqual(CursorSmoother.render(track: cropped, style: CursorStyle(), at: 0).opacity, 0)
        XCTAssertEqual(CursorSmoother.render(track: cropped, style: CursorStyle(), at: 1).opacity, 1)
    }
}
