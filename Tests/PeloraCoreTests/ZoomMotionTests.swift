import XCTest
@testable import PeloraCore

final class ZoomMotionTests: XCTestCase {
    private let a = Vec2(x: 0.28, y: 0.58)
    private let b = Vec2(x: 0.72, y: 0.34)

    private func click(_ time: Double, _ point: Vec2) -> ClickEvent {
        ClickEvent(time: time, position: point, button: .left, isDown: true)
    }

    private func pose(_ t: Double, _ track: CursorTrack, _ mode: ZoomFocus) -> CameraPose {
        let z = ZoomSegment(takeID: UUID(), sourceStart: 0, sourceEnd: 5, scale: 2,
                            focus: mode, pinnedPoint: a)
        return ZoomEngine.pose(at: t, track: track, segments: [z], settings: ZoomSettings())
    }

    func testAutomaticZoomGlidesOnceBetweenClicksIgnoringDetours() {
        let track = CursorTrack(samples: [
            CursorSample(time: 0, position: a),
            CursorSample(time: 2, position: Vec2(x: 0.95, y: 0.9)),
            CursorSample(time: 3, position: Vec2(x: 0.07, y: 0.06)),
            CursorSample(time: 5, position: b)
        ], clicks: [click(1, a), click(2, Vec2(x: 0, y: 1)), click(4, b)])
        let segments = ZoomEngine.generate(takeID: UUID(), track: track, settings: ZoomSettings())
        XCTAssertEqual(segments.count, 1)
        XCTAssertEqual(segments.first?.focus, .endpoints)
        var previous = a
        for frame in 60...240 {
            let point = pose(Double(frame) / 60, track, .endpoints).center
            XCTAssertGreaterThanOrEqual(point.x + 1e-9, previous.x)
            XCTAssertLessThanOrEqual(point.y - 1e-9, previous.y)
            XCTAssertLessThan(point.distance(to: previous), 0.006)
            previous = point
        }
        XCTAssertEqual(previous.distance(to: b), 0, accuracy: 1e-8)
        let mid = pose(2.5, track, .endpoints)
        XCTAssertEqual(mid.center.distance(to: .lerp(a, b, 0.5)), 0, accuracy: 1e-8)
        XCTAssertEqual(pose(2.5, track, .pinned).center, a)
    }

    func testSingleClickAndTinyEndpointDisplacementsStayStill() {
        let samples = [CursorSample(time: 0, position: b), CursorSample(time: 5, position: b)]
        for clicks in [[click(1, a)], [click(1, a), click(4, a + Vec2(x: 0.01, y: -0.02))]] {
            let track = CursorTrack(samples: samples, clicks: clicks)
            XCTAssertEqual(pose(4, track, .endpoints).center, a)
        }
    }

    func testFollowSettlesAfterMovementAndDoesNotSnapBackWhenPointerExits() {
        var samples = [CursorSample(time: 0, position: a), CursorSample(time: 1, position: a)]
        for i in 0...120 {
            let offset = i.isMultiple(of: 2) ? 0.01 : -0.01
            samples.append(CursorSample(time: 1.5 + Double(i) / 60, position: b + Vec2(x: offset, y: -offset)))
        }
        samples.append(CursorSample(time: 3.52, position: .zero, outsideCapture: true))
        let track = CursorTrack(samples: samples, clicks: [click(1, a)])
        let settled = pose(2.8, track, .followCursor).center
        XCTAssertGreaterThan(settled.x, 0.60)
        for i in 170...254 {
            XCTAssertEqual(pose(Double(i) / 60, track, .followCursor).center.distance(to: settled), 0, accuracy: 0.000001)
        }
        let previous = pose(1.25, track, .followCursor)
        _ = pose(4, track, .followCursor)
        XCTAssertEqual(pose(1.25, track, .followCursor), previous)
        for i in 61...160 {
            let now = pose(Double(i) / 60, track, .followCursor)
            let before = pose(Double(i-1) / 60, track, .followCursor)
            XCTAssertLessThan(now.center.distance(to: before.center), 0.021)
        }
    }

    func testManualEndpointsAndMissingTrack() {
        let samples = [CursorSample(time: 0, position: a), CursorSample(time: 5, position: b)]
        let track = CursorTrack(samples: samples)
        XCTAssertEqual(pose(1, track, .endpoints).center, a)
        XCTAssertEqual(pose(4, track, .endpoints).center, b)
        for mode in ZoomFocus.allCases {
            XCTAssertEqual(pose(2, CursorTrack(), mode).center, a)
        }
    }

    func testOldCameraSettingsKeepFollowAndNewChoicesRoundTrip() throws {
        let legacy = try JSONDecoder().decode(ZoomSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(legacy.focus, .followCursor)
        for mode in ZoomFocus.allCases {
            let settings = ZoomSettings(focus: mode)
            XCTAssertEqual(try JSONDecoder().decode(ZoomSettings.self, from: JSONEncoder().encode(settings)), settings)
        }
    }
}
