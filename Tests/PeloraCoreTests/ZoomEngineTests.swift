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
}
