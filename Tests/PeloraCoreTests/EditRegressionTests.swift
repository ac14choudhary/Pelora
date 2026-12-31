import XCTest
@testable import PeloraCore

final class EditRegressionTests: XCTestCase {
    func testMoveKeepsLayoutsOnTheSameClipsAndSplitsAcrossInsertedMaterial() {
        let a = Clip(takeID: UUID(), sourceStart: 0, sourceEnd: 2)
        let b = Clip(takeID: a.takeID, sourceStart: 0, sourceEnd: 2)
        let c = Clip(takeID: UUID(), sourceStart: 0, sourceEnd: 1)
        let layout = LayoutSegment(outputStart: 1, outputEnd: 3, webcam: WebcamLayout(), stage: .split)
        var film = ProjectDocument(timeline: Timeline(clips: [a, b, c]), layouts: [layout],
                                   finish: FilmFinish(flags: [1, 2, 3, 4]))
        let next = film.editTimeline(playhead: 2.5) { $0.move(clipID: c.id, to: 1) }
        XCTAssertEqual(next, 3.5)
        XCTAssertEqual(film.resolvedFinish.flags, [1, 2, 3, 4])
        XCTAssertEqual(film.layouts.map(\.outputStart), [1, 3])
        XCTAssertEqual(film.layouts.map(\.outputEnd), [2, 4])
        XCTAssertEqual(Set(film.layouts.map(\.id)).count, 2)
        XCTAssertEqual(film.cameraStage(atOutputTime: 2), .overlay)
        XCTAssertEqual(film.cameraStage(atOutputTime: 3), .split)
        let afterDelete = film.editTimeline(playhead: 3.5) { $0.delete(clipID: a.id) }
        XCTAssertEqual(afterDelete, 1.5)
        XCTAssertEqual(film.resolvedFinish.flags, [0, 1, 2])
        XCTAssertEqual(film.layouts.map(\.outputStart), [1])
        XCTAssertEqual(film.layouts.map(\.outputEnd), [2])
    }

    func testBacktrackingATrimRestoresTemporarilyRemovedEdits() {
        let a = Clip(takeID: UUID(), sourceStart: 0, sourceEnd: 6, speed: 2)
        let layout = LayoutSegment(outputStart: 1, outputEnd: 2, webcam: WebcamLayout())
        var film = ProjectDocument(timeline: Timeline(clips: [a]), layouts: [layout], finish: FilmFinish(flags: [1, 2]))
        let original = film
        film.editTimeline(playhead: 0, from: original) { $0.trim(clipID: a.id, sourceStart: 5, takeDuration: 6) }
        XCTAssertTrue(film.resolvedFinish.flags.isEmpty)
        XCTAssertTrue(film.layouts.isEmpty)
        film.editTimeline(playhead: 0, from: original) { $0.trim(clipID: a.id, sourceStart: 1, takeDuration: 6) }
        XCTAssertEqual(film.resolvedFinish.flags, [0.5, 1.5])
        XCTAssertEqual(film.layouts.first?.outputStart, 0.5)
        XCTAssertEqual(film.layouts.first?.outputEnd, 1.5)
    }

    func testSplitAndTranscriptCutsCarryClipSettingsToSurvivingPieces() throws {
        let a = Clip(takeID: UUID(), sourceStart: 0, sourceEnd: 6, speed: 2)
        var film = ProjectDocument(timeline: Timeline(clips: [a]),
                                   finish: FilmFinish(flags: [1, 2.5], smoothClips: [a.id: false]))
        film.editTimeline(playhead: 1) { _ = $0.split(atOutputTime: 1) }
        XCTAssertEqual(film.resolvedFinish.smoothClips.count, 2)
        let afterCut = film.editTimeline(playhead: 1.75) { timeline in
            timeline.cutSource(takeID: a.takeID, start: 3, end: 4)
            timeline.cutSource(takeID: a.takeID, start: 1, end: 3)
        }
        XCTAssertEqual(afterCut, 0.5)
        XCTAssertEqual(film.resolvedFinish.flags, [1])
        XCTAssertEqual(film.resolvedFinish.smoothClips.count, 2)
        for clip in film.timeline.clips { XCTAssertEqual(film.resolvedFinish.smoothClips[clip.id], false) }
        XCTAssertEqual(try ProjectDocument.decode(ProjectDocument.encode(film)), film)
    }

    func testTypingOnlyTouchesSelectedRetainedSourceAndIsIdempotent() {
        let keys = [1.0, 1.5, 2.0, 2.5, 3.0].map { KeyEvent(time: $0, isShortcut: false, isTyping: true) }
        let take = Take(name: "A", duration: 6, pixelWidth: 1920, pixelHeight: 1080, screenFile: "a.mov",
                        cursor: CursorTrack(keys: keys))
        let a = Clip(takeID: take.id, sourceStart: 0, sourceEnd: 6)
        let b = Clip(takeID: take.id, sourceStart: 2.5, sourceEnd: 5, volume: 0.4, hideCursor: true)
        var film = ProjectDocument(takes: [take], timeline: Timeline(clips: [a, b]),
                                   finish: FilmFinish(flags: [1, 7], smoothClips: [b.id: false]))
        XCTAssertEqual(film.speedUpTyping(in: b.id, playhead: 7) ?? 0, 6.7, accuracy: 0.0001)
        XCTAssertEqual(film.timeline.clips.first, a)
        XCTAssertEqual(film.timeline.clips.map(\.speed), [1, 2.5, 1])
        XCTAssertEqual(film.timeline.clips.map(\.sourceStart), [0, 2.5, 3])
        XCTAssertEqual(film.resolvedFinish.flags, [1, 6.7])
        XCTAssertEqual(film.timeline.clips.last?.volume, 0.4)
        XCTAssertTrue(film.timeline.clips.last?.hideCursor == true)
        XCTAssertEqual(film.resolvedFinish.smoothClips.count, 2)
        XCTAssertNil(film.speedUpTyping(in: b.id, playhead: 7))
    }

    func testTranscriptCutPreservesSingleFramesAndHalfOpenSeams() {
        let a = Clip(takeID: UUID(), sourceStart: 0, sourceEnd: 2)
        let other = Clip(takeID: UUID(), sourceStart: 0, sourceEnd: 1)
        let b = Clip(takeID: a.takeID, sourceStart: 2, sourceEnd: 4)
        var timeline = Timeline(clips: [a, other, b])
        XCTAssertEqual(timeline.outputTime(takeID: a.takeID, sourceTime: 2), 3)
        timeline.cutSource(takeID: a.takeID, start: 0.02, end: 1.98)
        XCTAssertEqual(timeline.outputDuration, 3.04, accuracy: 0.00001)
        timeline.trim(clipID: a.id, sourceStart: -1, takeDuration: 4)
        XCTAssertEqual(timeline.clips.first?.sourceStart, 0)
        XCTAssertEqual(timeline.clips.first?.sourceEnd, 0.02)
        timeline.trim(clipID: b.id, sourceStart: 4.5, sourceEnd: 5.5, takeDuration: 6)
        XCTAssertEqual(timeline.clips.last?.sourceStart, 4.5)
        XCTAssertEqual(timeline.clips.last?.sourceEnd, 5.5)
    }

    func testCaptionSeamsAndExportUseFilmOrderWithRepeatedClipsAndRoundedTimes() {
        let a = Clip(takeID: UUID(), sourceStart: 0, sourceEnd: 3)
        let b = Clip(takeID: UUID(), sourceStart: 0, sourceEnd: 2)
        let c = Clip(takeID: a.takeID, sourceStart: 0, sourceEnd: 3)
        let cues = [
            CaptionCue(takeID: a.takeID, sourceStart: 0.5, sourceEnd: 1.9999, text: "first"),
            CaptionCue(takeID: a.takeID, sourceStart: 1.9999, sourceEnd: 3, text: "second"),
            CaptionCue(takeID: b.takeID, sourceStart: 0, sourceEnd: 1, text: "third")
        ]
        XCTAssertEqual(CaptionEditor.cue(at: 1.9999, takeID: a.takeID, cues: cues)?.text, "second")
        let srt = CaptionEditor.srt(cues: cues, timeline: Timeline(clips: [a, b, c]))
        XCTAssertTrue(srt.contains("00:00:00,500 --> 00:00:02,000"))
        XCTAssertEqual(srt.components(separatedBy: "\n\n").compactMap { $0.split(separator: "\n").last },
                       ["first", "second", "third", "first", "second"])
    }

    func testManualFocusWinsAfterRegeneration() {
        let track = CursorTrack(clicks: [ClickEvent(time: 1, position: Vec2(x: 0.8, y: 0.5), button: .left, isDown: true)])
        let take = Take(name: "A", duration: 4, pixelWidth: 1920, pixelHeight: 1080, screenFile: "a.mov", cursor: track)
        let anchor = Vec2(x: 0.3, y: 0.6)
        let manual = ZoomSegment(takeID: take.id, sourceStart: 0, sourceEnd: 3, scale: 3,
                                 focus: .pinned, pinnedPoint: anchor, generated: false)
        var film = ProjectDocument(takes: [take], zooms: [manual])
        film.regenerateZooms(for: take.id)
        XCTAssertEqual(film.zooms.count, 2)
        let pose = ZoomEngine.pose(at: 1, track: track, segments: film.zooms, settings: film.zoomSettings)
        XCTAssertEqual(pose.scale, 3)
        XCTAssertLessThan(pose.center.distance(to: anchor), 0.00001)
    }

    func testPrivacyDoesNotDropNearbyFacesOrExposeOverlappingSensitiveTokens() {
        func face(_ x: Double) -> DetectedRegion {
            DetectedRegion(rect: Rect2(x: x, y: 0.25, width: 0.2, height: 0.2), label: "face")
        }
        let samples = [
            RegionSample(time: 0, regions: [face(0.1), face(0.24)]),
            RegionSample(time: 0.3, regions: [face(0.16), face(0.29)])
        ]
        let masks = RegionTracker.masks(takeID: UUID(), samples: samples)
        let active = masks.filter { $0.contains(sourceTime: 0.2) }
        XCTAssertEqual(active.count, 2)
        XCTAssertTrue(active.contains { $0.rect.minX <= 0.1 && $0.rect.maxX >= 0.36 })
        XCTAssertTrue(active.contains { $0.rect.minX <= 0.24 && $0.rect.maxX >= 0.49 })
        XCTAssertEqual(RedactionScanner.redacted("123456789 12345@example.test"), "••••")
    }

    func testCropOffsetsChangeTheFullFrameAndReadoutsAgreeWithRender() {
        let left = CropMath.adjusting(.unit, \.x, to: 0.25)
        let crop = CropMath.adjusting(left, \.y, to: 0.125)
        XCTAssertEqual(crop, Rect2(x: 0.25, y: 0.125, width: 0.75, height: 0.875))
        XCTAssertEqual(CropMath.remap(Vec2(x: 0.25, y: 0.125), crop: crop), .zero)
        XCTAssertEqual(CropMath.adjusting(left, \.x, to: 0), .unit)
        let wider = CropMath.adjusting(crop, \.width, to: 1)
        XCTAssertEqual(wider.x, 0)
        XCTAssertEqual(CropMath.adjusting(wider, \.height, to: 1), .unit)
        let moved = CropMath.adjusting(Rect2(x: 0, y: 0, width: 0.5, height: 0.5), \.x, to: 0.3)
        XCTAssertEqual(moved.width, 0.5)
        XCTAssertEqual(moved, CropMath.clamped(moved))
    }

    func testTopmostLayoutDrivesCameraAndEndCannotCrossStart() {
        let clip = Clip(takeID: UUID(), sourceStart: 0, sourceEnd: 4)
        let a = LayoutSegment(outputStart: 0, outputEnd: 4, webcam: WebcamLayout(), stage: .full)
        let b = LayoutSegment(outputStart: 1, outputEnd: 3, webcam: WebcamLayout(size: 0.32),
                              stage: .split, splitAxis: .stacked)
        var film = ProjectDocument(timeline: Timeline(clips: [clip]), layouts: [a, b])
        XCTAssertEqual(film.webcamLayout(atOutputTime: 1).size, 0.32)
        XCTAssertEqual(film.splitAxis(atOutputTime: 1), .stacked)
        XCTAssertEqual(film.cameraStage(atOutputTime: 1), .split)
        XCTAssertEqual(film.cameraStage(atOutputTime: 3), .full)
        film.setLayoutBoundary(b.id, \.outputStart, to: 8)
        XCTAssertEqual(film.layouts[1].outputStart, 2.95, accuracy: 0.0001)
        film.setLayoutBoundary(b.id, \.outputEnd, to: 0)
        XCTAssertEqual(film.layouts[1].outputEnd, 3, accuracy: 0.0001)
        film.setLayoutBoundary(b.id, \.outputEnd, to: 9)
        XCTAssertEqual(film.layouts[1].outputEnd, 4)
        film.timeline.clips[0].sourceEnd = 0.02
        film.setLayoutBoundary(b.id, \.outputStart, to: 1)
        XCTAssertEqual(film.layouts[1].outputStart, 0)
        XCTAssertEqual(film.layouts[1].outputEnd, 0.02)
    }
}
