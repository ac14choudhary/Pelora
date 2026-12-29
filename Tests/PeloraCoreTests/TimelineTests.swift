import XCTest
@testable import PeloraCore

final class TimelineTests: XCTestCase {
    func testSpeedShortensOutputDuration() {
        let take = UUID()
        var timeline = Timeline(clips: [
            Clip(takeID: take, sourceStart: 0, sourceEnd: 4, speed: 2)
        ])
        XCTAssertEqual(timeline.outputDuration, 2, accuracy: 0.0001)
        timeline.setSpeed(clipID: timeline.clips[0].id, speed: 1)
        XCTAssertEqual(timeline.outputDuration, 4, accuracy: 0.0001)
    }

    func testSplitCreatesTwoClips() {
        let take = UUID()
        var timeline = Timeline(clips: [
            Clip(takeID: take, sourceStart: 0, sourceEnd: 6)
        ])
        let newID = timeline.split(atOutputTime: 2)
        XCTAssertNotNil(newID)
        XCTAssertEqual(timeline.clips.count, 2)
        XCTAssertEqual(timeline.clips[0].sourceEnd, 2, accuracy: 0.0001)
        XCTAssertEqual(timeline.clips[1].sourceStart, 2, accuracy: 0.0001)
        XCTAssertEqual(timeline.outputDuration, 6, accuracy: 0.0001)
    }

    func testLocateMapsOutputTimeThroughSpeed() {
        let take = UUID()
        let timeline = Timeline(clips: [
            Clip(takeID: take, sourceStart: 1, sourceEnd: 5, speed: 2)
        ])
        let moment = timeline.locate(outputTime: 1)
        XCTAssertEqual(moment?.sourceTime ?? -1, 3, accuracy: 0.0001)
    }

    func testCombiningTakesKeepsBothClips() {
        var document = ProjectDocument()
        let first = Take(name: "Take 1", duration: 3, pixelWidth: 100, pixelHeight: 100, screenFile: "a.mov")
        let second = Take(name: "Take 2", duration: 2, pixelWidth: 100, pixelHeight: 100, screenFile: "b.mov")
        document.appendTake(first)
        document.appendTake(second)
        XCTAssertEqual(document.takes.count, 2)
        XCTAssertEqual(document.timeline.clips.count, 2)
        XCTAssertEqual(document.timeline.outputDuration, 5, accuracy: 0.0001)
    }

    func testTranscriptCutRemovesTheSpokenRange() {
        let take = UUID()
        var timeline = Timeline(clips: [
            Clip(takeID: take, sourceStart: 0, sourceEnd: 10)
        ])
        var cues = [
            CaptionCue(takeID: take, sourceStart: 2, sourceEnd: 4, text: "um"),
            CaptionCue(takeID: take, sourceStart: 5, sourceEnd: 6, text: "hello")
        ]
        CaptionEditor.applyDeletions(cueIDs: [cues[0].id], cues: &cues, timeline: &timeline)
        XCTAssertEqual(cues.count, 1)
        XCTAssertEqual(timeline.outputDuration, 8, accuracy: 0.0001)
        XCTAssertNil(timeline.outputTime(takeID: take, sourceTime: 3))
        XCTAssertNotNil(timeline.outputTime(takeID: take, sourceTime: 5.5))
    }

    func testReorderMovesAClip() {
        let take = UUID()
        let first = Clip(takeID: take, sourceStart: 0, sourceEnd: 1)
        let second = Clip(takeID: take, sourceStart: 1, sourceEnd: 2)
        var timeline = Timeline(clips: [first, second])
        timeline.move(clipID: second.id, to: 0)
        XCTAssertEqual(timeline.clips.first?.id, second.id)
    }
}
