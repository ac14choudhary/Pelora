import XCTest
@testable import PeloraCore

final class ZoomEngineTests: XCTestCase {
    func testZoomStartsBeforeTheClick() {
        let takeID = UUID()
        let track = CursorTrack(
            samples: [
                CursorSample(time: 0, position: Vec2(x: 0.3, y: 0.3)),
                CursorSample(time: 2, position: Vec2(x: 0.3, y: 0.3))
            ],
            clicks: [
                ClickEvent(time: 1.2, position: Vec2(x: 0.3, y: 0.3), button: .left, isDown: true)
            ]
        )
        let settings = ZoomSettings(leadIn: 0.7, leadOut: 1.2)
        let zooms = ZoomEngine.generate(takeID: takeID, track: track, settings: settings)
        XCTAssertEqual(zooms.count, 1)
        XCTAssertEqual(zooms[0].sourceStart, 0.5, accuracy: 0.001)
        XCTAssertGreaterThan(zooms[0].sourceEnd, 1.2)
    }

    func testNearbyClicksMergeIntoOneZoom() {
        let takeID = UUID()
        let track = CursorTrack(
            samples: [
                CursorSample(time: 0, position: Vec2(x: 0.4, y: 0.4)),
                CursorSample(time: 4, position: Vec2(x: 0.45, y: 0.42))
            ],
            clicks: [
                ClickEvent(time: 1.0, position: Vec2(x: 0.40, y: 0.40), button: .left, isDown: true),
                ClickEvent(time: 2.2, position: Vec2(x: 0.46, y: 0.43), button: .left, isDown: true)
            ]
        )
        let zooms = ZoomEngine.generate(takeID: takeID, track: track, settings: ZoomSettings())
        XCTAssertEqual(zooms.count, 1)
    }

    func testDistantClicksStaySeparate() {
        let takeID = UUID()
        let track = CursorTrack(
            samples: [
                CursorSample(time: 0, position: Vec2(x: 0.1, y: 0.1)),
                CursorSample(time: 8, position: Vec2(x: 0.9, y: 0.9))
            ],
            clicks: [
                ClickEvent(time: 1.0, position: Vec2(x: 0.1, y: 0.1), button: .left, isDown: true),
                ClickEvent(time: 6.0, position: Vec2(x: 0.9, y: 0.9), button: .left, isDown: true)
            ]
        )
        let zooms = ZoomEngine.generate(takeID: takeID, track: track, settings: ZoomSettings())
        XCTAssertEqual(zooms.count, 2)
    }

    func testCameraZoomsAndStaysInsideTheFrame() {
        let takeID = UUID()
        let track = CursorTrack(
            samples: [
                CursorSample(time: 0, position: Vec2(x: 0.05, y: 0.05)),
                CursorSample(time: 2, position: Vec2(x: 0.08, y: 0.92))
            ],
            clicks: [
                ClickEvent(time: 1.0, position: Vec2(x: 0.05, y: 0.05), button: .left, isDown: true)
            ]
        )
        let settings = ZoomSettings()
        let zooms = ZoomEngine.generate(takeID: takeID, track: track, settings: settings)
        let pose = ZoomEngine.pose(at: 1.0, track: track, segments: zooms, settings: settings)
        XCTAssertGreaterThan(pose.scale, 1.4)
        let rect = ZoomEngine.visibleRect(for: pose)
        XCTAssertGreaterThanOrEqual(rect.minX, -0.0001)
        XCTAssertGreaterThanOrEqual(rect.minY, -0.0001)
        XCTAssertLessThanOrEqual(rect.maxX, 1.0001)
        XCTAssertLessThanOrEqual(rect.maxY, 1.0001)
    }

    func testDisabledZoomLeavesTheCameraWide() {
        let pose = ZoomEngine.pose(
            at: 1,
            track: CursorTrack(),
            segments: [],
            settings: ZoomSettings()
        )
        XCTAssertEqual(pose.scale, 1, accuracy: 0.0001)
    }

    func testSixtyHzRampsAtAnEdgeStaySmoothAndReturnToFullFrame() {
        let zoom = ZoomSegment(takeID: UUID(), sourceStart: 0, sourceEnd: 2,
                               scale: 2, focus: .pinned, pinnedPoint: Vec2(x: 0.02, y: 0.98))
        let frames = (0...120).map {
            ZoomEngine.pose(at: Double($0) / 60, track: CursorTrack(), segments: [zoom], settings: ZoomSettings())
        }
        XCTAssertEqual(frames.first, .identity)
        XCTAssertEqual(frames.last, .identity)
        XCTAssertEqual(frames[60].scale, 2, accuracy: 1e-8)
        for i in 1...37 {
            let rect = ZoomEngine.visibleRect(for: frames[i])
            XCTAssertGreaterThan(frames[i].scale, frames[i-1].scale)
            XCTAssertEqual(frames[i].scale, frames[120-i].scale, accuracy: 1e-8)
            XCTAssertEqual(rect.minX, 0, accuracy: 1e-8)
            XCTAssertEqual(rect.maxY, 1, accuracy: 1e-8)
        }
        XCTAssertLessThan(frames[1].scale - 1, 0.001)
    }

    func testTypingHoldsFocusAndTakeEndClipsTheRelease() {
        let keys = (1...10).map { KeyEvent(time: Double($0) / 2, isShortcut: false, isTyping: true) }
        let track = CursorTrack(keys: keys)
        let zooms = ZoomEngine.generate(takeID: UUID(), track: track, settings: ZoomSettings(), duration: 6)
        XCTAssertEqual(zooms.count, 1)
        XCTAssertEqual(zooms.first?.sourceEnd, 6)
        XCTAssertEqual(ZoomEngine.pose(at: 5, track: track, segments: zooms, settings: ZoomSettings()).scale, 1.85, accuracy: 1e-8)
        XCTAssertEqual(ZoomEngine.pose(at: 6, track: track, segments: zooms, settings: ZoomSettings()), .identity)
    }

    func testSmallPointerMotionDoesNotMoveTheFocus() {
        let anchor = Vec2(x: 0.44, y: 0.57)
        let track = CursorTrack(samples: [
            CursorSample(time: 0, position: anchor),
            CursorSample(time: 2, position: Vec2(x: 0.47, y: 0.54))
        ], clicks: [ClickEvent(time: 1, position: anchor, button: .left, isDown: true)])
        let zooms = ZoomEngine.generate(takeID: UUID(), track: track, settings: ZoomSettings())
        for frame in 60...115 {
            let pose = ZoomEngine.pose(at: Double(frame) / 60, track: track, segments: zooms, settings: ZoomSettings())
            XCTAssertLessThan(pose.center.distance(to: anchor), 0.00001)
        }
    }

    func testAutoOffPreservesManualZoomAndOverlapDoesNotSnap() {
        let automatic = ZoomSegment(takeID: UUID(), sourceStart: 0, sourceEnd: 4, scale: 2, focus: .pinned)
        let manual = ZoomSegment(takeID: automatic.takeID, sourceStart: 1, sourceEnd: 3, scale: 1.5, focus: .pinned, generated: false)
        func pose(_ time: Double, enabled: Bool) -> CameraPose {
            ZoomEngine.pose(at: time, track: CursorTrack(), segments: [automatic, manual],
                            settings: ZoomSettings(enabled: enabled))
        }
        XCTAssertEqual(pose(1, enabled: false), .identity)
        XCTAssertEqual(pose(2, enabled: false).scale, 1.5, accuracy: 1e-8)
        XCTAssertEqual(pose(1, enabled: true).scale, 2, accuracy: 1e-8)
        XCTAssertEqual(pose(1 + 1.0 / 60, enabled: true).scale, 2, accuracy: 0.001)
    }
}
