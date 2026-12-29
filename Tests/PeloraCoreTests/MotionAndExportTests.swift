import XCTest
@testable import PeloraCore

final class MotionAndExportTests: XCTestCase {
    func testZoomEaseStartsWideAndPeaksInsideTheSegment() {
        let takeID = UUID()
        let track = CursorTrack(samples: [
            CursorSample(time: 0, position: Vec2(x: 0.5, y: 0.5)),
            CursorSample(time: 3, position: Vec2(x: 0.5, y: 0.5))
        ])
        let segment = ZoomSegment(
            takeID: takeID,
            sourceStart: 0.4,
            sourceEnd: 2.4,
            scale: 2,
            focus: .pinned,
            pinnedPoint: Vec2(x: 0.5, y: 0.5),
            generated: false
        )
        let settings = ZoomSettings(ease: 0.4)
        let start = ZoomEngine.pose(at: 0.4, track: track, segments: [segment], settings: settings)
        let mid = ZoomEngine.pose(at: 1.4, track: track, segments: [segment], settings: settings)
        let end = ZoomEngine.pose(at: 2.4, track: track, segments: [segment], settings: settings)
        XCTAssertEqual(start.scale, 1, accuracy: 0.001)
        XCTAssertGreaterThan(mid.scale, 1.8)
        XCTAssertEqual(end.scale, 1, accuracy: 0.001)
    }

    func testDisabledSegmentDoesNotZoom() {
        let takeID = UUID()
        var segment = ZoomSegment(takeID: takeID, sourceStart: 0, sourceEnd: 2, scale: 2)
        segment.enabled = false
        let pose = ZoomEngine.pose(
            at: 1,
            track: CursorTrack(),
            segments: [segment],
            settings: ZoomSettings()
        )
        XCTAssertEqual(pose.scale, 1, accuracy: 0.0001)
    }

    func testTypingBurstCreatesAZoom() {
        let takeID = UUID()
        let track = CursorTrack(
            samples: [
                CursorSample(time: 0, position: Vec2(x: 0.3, y: 0.6)),
                CursorSample(time: 3, position: Vec2(x: 0.3, y: 0.6))
            ],
            keys: [
                KeyEvent(time: 1.0, isShortcut: false, isTyping: true),
                KeyEvent(time: 1.2, isShortcut: false, isTyping: true),
                KeyEvent(time: 1.4, isShortcut: false, isTyping: true)
            ]
        )
        let zooms = ZoomEngine.generate(takeID: takeID, track: track, settings: ZoomSettings())
        XCTAssertEqual(zooms.count, 1)
        XCTAssertLessThan(zooms[0].sourceStart, 1.0)
        XCTAssertGreaterThan(zooms[0].sourceEnd, 1.0)
    }

    func testLowerSmoothingStaysCloserToTheRawPath() {
        let track = CursorTrack(samples: [
            CursorSample(time: 0, position: Vec2(x: 0.1, y: 0.1)),
            CursorSample(time: 0.2, position: Vec2(x: 0.1, y: 0.1)),
            CursorSample(time: 0.21, position: Vec2(x: 0.9, y: 0.8)),
            CursorSample(time: 0.4, position: Vec2(x: 0.9, y: 0.8))
        ])
        let raw = track.sample(at: 0.24).position
        let tight = CursorSmoother.render(
            track: track,
            style: CursorStyle(smoothing: 0, hideWhenIdle: false),
            at: 0.24
        )
        let loose = CursorSmoother.render(
            track: track,
            style: CursorStyle(smoothing: 1, hideWhenIdle: false),
            at: 0.24
        )
        XCTAssertLessThan(tight.position.distance(to: raw), loose.position.distance(to: raw))
    }

    func testCursorSampleInterpolatesAndClamps() {
        let track = CursorTrack(samples: [
            CursorSample(time: 0, position: Vec2(x: 0, y: 0)),
            CursorSample(time: 2, position: Vec2(x: 1, y: 0.5))
        ])
        XCTAssertEqual(track.sample(at: -1).position.x, 0, accuracy: 0.0001)
        XCTAssertEqual(track.sample(at: 1).position.x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(track.sample(at: 9).position.y, 0.5, accuracy: 0.0001)
    }

    func testProjectRoundTripKeepsEditsMasksAndExport() throws {
        var document = ProjectDocument(name: "Round trip")
        let take = Take(
            name: "Take 1",
            duration: 5,
            pixelWidth: 1280,
            pixelHeight: 720,
            screenFile: "takes/one/screen.mov",
            microphoneFile: "takes/one/microphone.m4a",
            cursor: CursorTrack(
                samples: [
                    CursorSample(time: 0, position: Vec2(x: 0.1, y: 0.2)),
                    CursorSample(time: 5, position: Vec2(x: 0.8, y: 0.7))
                ],
                clicks: [ClickEvent(time: 1.5, position: Vec2(x: 0.4, y: 0.4), button: .left, isDown: true)]
            )
        )
        document.appendTake(take)
        document.timeline.trim(clipID: document.timeline.clips[0].id, sourceStart: 0.5, sourceEnd: 4.5, takeDuration: 5)
        document.timeline.setSpeed(clipID: document.timeline.clips[0].id, speed: 1.5)
        document.masks = [
            MaskRegion(
                takeID: take.id,
                sourceStart: 1,
                sourceEnd: 2,
                rect: Rect2(x: 0.1, y: 0.1, width: 0.2, height: 0.1),
                label: "email"
            )
        ]
        document.captions = [
            CaptionCue(takeID: take.id, sourceStart: 1, sourceEnd: 2, text: "Hello")
        ]
        document.export = ExportSpec(format: .mov, longEdge: 1280, fps: 30, quality: .standard)
        document.style.aspect = .vertical

        let decoded = try ProjectDocument.decode(try ProjectDocument.encode(document))
        XCTAssertEqual(decoded, document)
        XCTAssertEqual(decoded.timeline.clips[0].sourceStart, 0.5, accuracy: 0.0001)
        XCTAssertEqual(decoded.export.format, .mov)
        XCTAssertEqual(decoded.style.aspect, .vertical)
    }

    func testExportCanvasAndBitrateForEveryAspect() {
        let spec = ExportSpec(format: .mp4, longEdge: 1920, fps: 60, quality: .high)
        let wide = spec.canvas(aspect: .wide)
        XCTAssertEqual(wide.width, 1920)
        XCTAssertEqual(wide.height, 1080)

        let vertical = spec.canvas(aspect: .vertical)
        XCTAssertEqual(vertical.width, 1080)
        XCTAssertEqual(vertical.height, 1920)

        let square = spec.canvas(aspect: .square)
        XCTAssertEqual(square.width, 1920)
        XCTAssertEqual(square.height, 1920)

        let portrait = spec.canvas(aspect: .portrait)
        XCTAssertEqual(portrait.width, 1536)
        XCTAssertEqual(portrait.height, 1920)

        XCTAssertGreaterThan(spec.estimatedBitrate(aspect: .square), spec.estimatedBitrate(aspect: .wide))
        XCTAssertEqual(ExportFormat.mp4.fileExtension, "mp4")
        XCTAssertEqual(ExportFormat.mov.fileExtension, "mov")
        XCTAssertEqual(ExportFormat.gif.fileExtension, "gif")
    }
}
