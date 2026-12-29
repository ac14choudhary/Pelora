import XCTest
@testable import PeloraCore

final class TimelineEditingTests: XCTestCase {
    func testTrimClampsToTakeAndKeepsMinimumDuration() {
        let take = UUID()
        var timeline = Timeline(clips: [
            Clip(takeID: take, sourceStart: 1, sourceEnd: 5)
        ])
        let id = timeline.clips[0].id
        timeline.trim(clipID: id, sourceStart: -2, sourceEnd: 99, takeDuration: 6)
        XCTAssertEqual(timeline.clips[0].sourceStart, 0, accuracy: 0.0001)
        XCTAssertEqual(timeline.clips[0].sourceEnd, 6, accuracy: 0.0001)

        timeline.trim(clipID: id, sourceStart: 5.99, takeDuration: 6)
        XCTAssertEqual(timeline.clips[0].sourceStart, 5.95, accuracy: 0.0001)
        timeline.trim(clipID: id, sourceEnd: 5.90, takeDuration: 6)
        XCTAssertEqual(timeline.clips[0].sourceEnd, 6.0, accuracy: 0.0001)
    }

    func testSplitNearEdgesIsRejected() {
        let take = UUID()
        var timeline = Timeline(clips: [
            Clip(takeID: take, sourceStart: 0, sourceEnd: 4)
        ])
        XCTAssertNil(timeline.split(atOutputTime: 0.01))
        XCTAssertNil(timeline.split(atOutputTime: 3.99))
        XCTAssertEqual(timeline.clips.count, 1)
    }

    func testDeleteRemovesClipAndKeepsTheRest() {
        let take = UUID()
        let first = Clip(takeID: take, sourceStart: 0, sourceEnd: 2)
        let second = Clip(takeID: take, sourceStart: 2, sourceEnd: 5)
        var timeline = Timeline(clips: [first, second])
        timeline.delete(clipID: first.id)
        XCTAssertEqual(timeline.clips.map(\.id), [second.id])
        XCTAssertEqual(timeline.outputDuration, 3, accuracy: 0.0001)
    }

    func testVolumeStaysOnTheClip() {
        let take = UUID()
        var timeline = Timeline(clips: [
            Clip(takeID: take, sourceStart: 0, sourceEnd: 2, volume: 1)
        ])
        timeline.clips[0].volume = 0.35
        XCTAssertEqual(timeline.clips[0].volume, 0.35, accuracy: 0.0001)
        XCTAssertEqual(timeline.outputDuration, 2, accuracy: 0.0001)
    }

    func testSpeedIsClampedAndChangesOutputTime() {
        let take = UUID()
        var timeline = Timeline(clips: [
            Clip(takeID: take, sourceStart: 0, sourceEnd: 4)
        ])
        let id = timeline.clips[0].id
        timeline.setSpeed(clipID: id, speed: 0.1)
        XCTAssertEqual(timeline.clips[0].speed, 0.25, accuracy: 0.0001)
        timeline.setSpeed(clipID: id, speed: 20)
        XCTAssertEqual(timeline.clips[0].speed, 8, accuracy: 0.0001)
        timeline.setSpeed(clipID: id, speed: 2)
        XCTAssertEqual(timeline.outputDuration, 2, accuracy: 0.0001)
        XCTAssertEqual(timeline.outputTime(takeID: take, sourceTime: 2) ?? -1, 1, accuracy: 0.0001)
    }

    func testReorderAcrossThreeClips() {
        let take = UUID()
        let a = Clip(takeID: take, sourceStart: 0, sourceEnd: 1)
        let b = Clip(takeID: take, sourceStart: 1, sourceEnd: 2)
        let c = Clip(takeID: take, sourceStart: 2, sourceEnd: 3)
        var timeline = Timeline(clips: [a, b, c])
        timeline.move(clipID: a.id, to: 2)
        XCTAssertEqual(timeline.clips.map(\.id), [b.id, c.id, a.id])
        timeline.move(clipID: a.id, to: 0)
        XCTAssertEqual(timeline.clips.map(\.id), [a.id, b.id, c.id])
    }

    func testMultiTakeLocateAndCaptionCutStayOnTheRightTake() {
        var document = ProjectDocument()
        let first = Take(name: "Take 1", duration: 4, pixelWidth: 100, pixelHeight: 80, screenFile: "a.mov")
        let second = Take(name: "Take 2", duration: 3, pixelWidth: 100, pixelHeight: 80, screenFile: "b.mov")
        document.appendTake(first)
        document.appendTake(second)

        let moment = document.timeline.locate(outputTime: 4.5)
        XCTAssertEqual(moment?.clip.takeID, second.id)
        XCTAssertEqual(moment?.sourceTime ?? -1, 0.5, accuracy: 0.0001)

        var cues = [
            CaptionCue(takeID: first.id, sourceStart: 1, sourceEnd: 2, text: "cut me"),
            CaptionCue(takeID: second.id, sourceStart: 0.2, sourceEnd: 0.8, text: "keep me")
        ]
        CaptionEditor.applyDeletions(cueIDs: [cues[0].id], cues: &cues, timeline: &document.timeline)
        XCTAssertEqual(cues.count, 1)
        XCTAssertNil(document.timeline.outputTime(takeID: first.id, sourceTime: 1.5))
        XCTAssertNotNil(document.timeline.outputTime(takeID: second.id, sourceTime: 0.5))
        XCTAssertEqual(document.timeline.outputDuration, 6, accuracy: 0.0001)
    }

    func testCaptionExportTimesFollowCutsAndSpeed() {
        let take = UUID()
        let timeline = Timeline(clips: [
            Clip(takeID: take, sourceStart: 0, sourceEnd: 2, speed: 2),
            Clip(takeID: take, sourceStart: 4, sourceEnd: 6, speed: 1)
        ])
        let cues = [
            CaptionCue(takeID: take, sourceStart: 0.5, sourceEnd: 1.5, text: "fast"),
            CaptionCue(takeID: take, sourceStart: 2.5, sourceEnd: 3.5, text: "gone"),
            CaptionCue(takeID: take, sourceStart: 4.0, sourceEnd: 5.0, text: "later")
        ]
        let srt = CaptionEditor.srt(cues: cues, timeline: timeline)
        XCTAssertTrue(srt.contains("fast"))
        XCTAssertFalse(srt.contains("gone"))
        XCTAssertTrue(srt.contains("later"))
        XCTAssertTrue(srt.contains("00:00:00,250 --> 00:00:00,750"))
        XCTAssertTrue(srt.contains("00:00:01,000 --> 00:00:02,000"))
    }

    func testOutputSpansKeepAZoomThatExtendsPastTheTrimmedClip() {
        let take = UUID()
        let timeline = Timeline(clips: [
            Clip(takeID: take, sourceStart: 1, sourceEnd: 3, speed: 2)
        ])
        let spans = timeline.outputSpans(takeID: take, sourceStart: 0.2, sourceEnd: 4.5)
        XCTAssertEqual(spans.count, 1)
        XCTAssertEqual(spans[0].start, 0, accuracy: 0.0001)
        XCTAssertEqual(spans[0].end, 1, accuracy: 0.0001)
        XCTAssertNil(timeline.outputTime(takeID: take, sourceTime: 0.2))
        XCTAssertNil(timeline.outputTime(takeID: take, sourceTime: 4.5))
    }

    func testCaptionThatOnlyPartlySurvivesACutStillMaps() {
        let take = UUID()
        var timeline = Timeline(clips: [
            Clip(takeID: take, sourceStart: 0, sourceEnd: 6)
        ])
        timeline.cutSource(takeID: take, start: 2, end: 3)
        let cues = [
            CaptionCue(takeID: take, sourceStart: 1.5, sourceEnd: 2.5, text: "partial")
        ]
        let srt = CaptionEditor.srt(cues: cues, timeline: timeline)
        XCTAssertTrue(srt.contains("partial"))
        XCTAssertTrue(srt.contains("00:00:01,500 --> 00:00:02,000"))
    }
}
