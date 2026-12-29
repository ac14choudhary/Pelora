import XCTest
@testable import PeloraCore

final class FinishTests: XCTestCase {
    func testOlderProjectWithoutFinishStillOpens() throws {
        let document = ProjectDocument(name: "Older")
        let data = try ProjectDocument.encode(document)
        var object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        object?.removeValue(forKey: "finish")
        let stripped = try JSONSerialization.data(withJSONObject: object ?? [:])
        let decoded = try ProjectDocument.decode(stripped)
        XCTAssertEqual(decoded.name, "Older")
        XCTAssertEqual(decoded.resolvedFinish.cursorGlyph, .arrow)
        XCTAssertFalse(decoded.resolvedFinish.loopCursor)
    }

    func testClassicAndTallCanvasesAreEven() {
        let classic = CanvasMath.size(aspect: .classic, longEdge: 1920)
        XCTAssertEqual(classic.width, 1920)
        XCTAssertEqual(classic.height, 1440)
        let tall = CanvasMath.size(aspect: .tall, longEdge: 1920)
        XCTAssertEqual(tall.width, 1440)
        XCTAssertEqual(tall.height, 1920)
    }

    func testLoopReturnsPointerToTheStart() {
        let start = Vec2(x: 0.2, y: 0.3)
        let current = Vec2(x: 0.8, y: 0.7)
        let early = CursorLoop.position(current: current, start: start, outputTime: 0.4, duration: 2)
        let end = CursorLoop.position(current: current, start: start, outputTime: 2, duration: 2)
        XCTAssertEqual(early.x, current.x, accuracy: 0.0001)
        XCTAssertEqual(end.x, start.x, accuracy: 0.0001)
        XCTAssertEqual(end.y, start.y, accuracy: 0.0001)
    }

    func testCropRemapsPointerIntoTheKeptArea() {
        let crop = Rect2(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        let point = CropMath.remap(Vec2(x: 0.5, y: 0.5), crop: crop)
        XCTAssertEqual(point.x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(point.y, 0.5, accuracy: 0.0001)
        let edge = CropMath.remap(Vec2(x: 0.25, y: 0.75), crop: crop)
        XCTAssertEqual(edge.x, 0, accuracy: 0.0001)
        XCTAssertEqual(edge.y, 1, accuracy: 0.0001)
    }

    func testTypingSegmentsIgnoreShortBursts() {
        let track = CursorTrack(keys: [
            KeyEvent(time: 0.2, isShortcut: false, isTyping: true),
            KeyEvent(time: 0.4, isShortcut: false, isTyping: true),
            KeyEvent(time: 2.0, isShortcut: false, isTyping: true),
            KeyEvent(time: 2.4, isShortcut: false, isTyping: true),
            KeyEvent(time: 3.0, isShortcut: false, isTyping: true)
        ])
        let spans = TypingPace.segments(track: track, minimumDuration: 0.8)
        XCTAssertEqual(spans.count, 1)
        XCTAssertEqual(spans[0].start, 2.0, accuracy: 0.0001)
        XCTAssertEqual(spans[0].end, 3.0, accuracy: 0.0001)
    }

    func testProResUsesAMovExtension() {
        XCTAssertEqual(ExportFormat.prores.fileExtension, "mov")
    }

    func testFinishFillsMissingKeys() throws {
        let data = Data(#"{"loopCursor":true}"#.utf8)
        let finish = try JSONDecoder().decode(FilmFinish.self, from: data)
        XCTAssertTrue(finish.loopCursor)
        XCTAssertEqual(finish.cursorGlyph, .arrow)
        XCTAssertEqual(finish.shadowAngle, 90, accuracy: 0.001)
        XCTAssertTrue(finish.excludeNotifications)
    }

    func testCropStaysInsideTheTake() {
        let crop = CropMath.clamped(Rect2(x: 0.8, y: -0.2, width: 0.5, height: 1.4))
        XCTAssertEqual(crop.x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(crop.y, 0, accuracy: 0.0001)
        XCTAssertEqual(crop.width, 0.5, accuracy: 0.0001)
        XCTAssertEqual(crop.height, 1, accuracy: 0.0001)
    }

    func testAutoAspectPicksTheNearestShape() {
        XCTAssertEqual(AutoAspect.nearest(width: 1920, height: 1080), .wide)
        XCTAssertEqual(AutoAspect.nearest(width: 1080, height: 1920), .vertical)
        XCTAssertEqual(AutoAspect.nearest(width: 1440, height: 1080), .classic)
    }

    func testLookPresetKeepsCursorChoices() throws {
        var finish = FilmFinish.standard
        finish.cursorGlyph = .roundedArrow
        finish.cursorPaint = .outlined
        finish.trailLength = 5
        finish.cursorSpotlight = true
        let preset = LookPreset(
            name: "Desk",
            style: StageStyle(),
            cursorStyle: CursorStyle(smoothing: 0.35, size: 1.6),
            finish: finish,
            export: ExportSpec(format: .mp4, copyToClipboard: true)
        )
        let decoded = try JSONDecoder().decode(LookPreset.self, from: JSONEncoder().encode(preset))
        XCTAssertEqual(decoded.finish.cursorGlyph, .roundedArrow)
        XCTAssertEqual(decoded.finish.cursorPaint, .outlined)
        XCTAssertEqual(decoded.finish.trailLength, 5)
        XCTAssertTrue(decoded.finish.cursorSpotlight)
        XCTAssertTrue(decoded.export.copyToClipboard)
        XCTAssertEqual(decoded.cursorStyle.size, 1.6, accuracy: 0.0001)
    }

    func testHexColorRoundTrip() {
        let color = HexColor.parse("#C46A3A")
        XCTAssertEqual(color?.r ?? 0, 196.0 / 255.0, accuracy: 0.01)
        XCTAssertEqual(HexColor.string(RGBAColor(r: 1, g: 0, b: 0)), "#FF0000")
    }

    func testFillerAndPauseCleanup() {
        let take = UUID()
        let cues = [
            CaptionCue(takeID: take, sourceStart: 0, sourceEnd: 0.4, text: "Um"),
            CaptionCue(takeID: take, sourceStart: 2.0, sourceEnd: 3.0, text: "Open the film")
        ]
        XCTAssertEqual(TranscriptCleanup.fillerIDs(in: cues).count, 1)
        let pauses = TranscriptCleanup.longPauses(in: cues, minimum: 1.0)
        XCTAssertEqual(pauses.count, 1)
        XCTAssertGreaterThan(pauses[0].end - pauses[0].start, 1.0)
    }

    func testInstantZoomReachesScaleImmediately() {
        let takeID = UUID()
        let segment = ZoomSegment(takeID: takeID, sourceStart: 0.4, sourceEnd: 2.0, scale: 2, focus: .pinned, pinnedPoint: Vec2(x: 0.5, y: 0.5))
        let pose = ZoomEngine.pose(
            at: 0.45,
            track: CursorTrack(),
            segments: [segment],
            settings: ZoomSettings(instant: true)
        )
        XCTAssertGreaterThan(pose.scale, 1.9)
    }

    func testOlderZoomSettingsStillOpen() throws {
        let data = Data(#"{"enabled":true,"scale":1.8,"leadIn":0.7,"leadOut":1.4,"groupGap":2.4,"proximity":0.2,"ease":0.4}"#.utf8)
        let settings = try JSONDecoder().decode(ZoomSettings.self, from: data)
        XCTAssertFalse(settings.instant)
        XCTAssertEqual(settings.scale, 1.8, accuracy: 0.001)
    }

    func testFinishFillsLoupeAndPrivacyKeys() throws {
        let data = Data(#"{"loopCursor":true}"#.utf8)
        let finish = try JSONDecoder().decode(FilmFinish.self, from: data)
        XCTAssertEqual(finish.loupeSize, 0.28, accuracy: 0.001)
        XCTAssertEqual(finish.loupeStrength, 2.2, accuracy: 0.001)
        XCTAssertEqual(finish.clickScale, 1, accuracy: 0.001)
        XCTAssertTrue(finish.shortcutKeycaps)
        XCTAssertEqual(finish.splitAxis, .sideBySide)
        XCTAssertFalse(finish.hideSensitive)
        XCTAssertTrue(finish.faceBlurTakes.isEmpty)
        XCTAssertFalse(finish.transparentBackdrop)
    }

    func testLoupeMathClampsSizeAndStrength() {
        XCTAssertEqual(LoupeMath.clampedSize(0.02), 0.12, accuracy: 0.0001)
        XCTAssertEqual(LoupeMath.clampedSize(0.9), 0.55, accuracy: 0.0001)
        XCTAssertEqual(LoupeMath.clampedStrength(0.4), 1.2, accuracy: 0.0001)
        XCTAssertEqual(LoupeMath.clampedStrength(3), 3, accuracy: 0.0001)
    }

    func testProRes4444KeepsAlpha() {
        XCTAssertTrue(ProResProfile.fourFourFour.keepsAlpha)
        XCTAssertFalse(ProResProfile.hq.keepsAlpha)
        XCTAssertEqual(ProResProfile.fourFourFour.label, "4444")
    }

    func testOlderLayoutWithoutStageStillOpens() throws {
        let layout = LayoutSegment(outputStart: 0.2, outputEnd: 1.4, webcam: WebcamLayout())
        let data = try JSONEncoder().encode(layout)
        var object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        object?.removeValue(forKey: "stage")
        object?.removeValue(forKey: "splitAxis")
        let stripped = try JSONSerialization.data(withJSONObject: object ?? [:])
        let decoded = try JSONDecoder().decode(LayoutSegment.self, from: stripped)
        XCTAssertNil(decoded.stage)
        XCTAssertNil(decoded.splitAxis)
        XCTAssertEqual(decoded.outputStart, 0.2, accuracy: 0.0001)
    }

    func testLayoutStageOverridesTheFilmDefault() {
        var document = ProjectDocument()
        var finish = FilmFinish.standard
        finish.cameraStage = .overlay
        finish.splitAxis = .sideBySide
        document.finish = finish
        document.layouts = [
            LayoutSegment(
                outputStart: 1,
                outputEnd: 2,
                webcam: WebcamLayout(),
                stage: .split,
                splitAxis: .stacked
            )
        ]
        XCTAssertEqual(document.cameraStage(atOutputTime: 0.4), .overlay)
        XCTAssertEqual(document.cameraStage(atOutputTime: 1.2), .split)
        XCTAssertEqual(document.splitAxis(atOutputTime: 1.2), .stacked)
        XCTAssertEqual(document.splitAxis(atOutputTime: 2.4), .sideBySide)
    }

    func testRegionTrackerFollowsAScrollingBox() {
        let take = UUID()
        let samples = [
            RegionSample(time: 0.0, regions: [DetectedRegion(rect: Rect2(x: 0.20, y: 0.20, width: 0.18, height: 0.06), label: "email")]),
            RegionSample(time: 0.3, regions: [DetectedRegion(rect: Rect2(x: 0.20, y: 0.34, width: 0.18, height: 0.06), label: "email")]),
            RegionSample(time: 0.6, regions: [DetectedRegion(rect: Rect2(x: 0.21, y: 0.48, width: 0.18, height: 0.06), label: "email")])
        ]
        let masks = RegionTracker.masks(takeID: take, samples: samples)
        XCTAssertEqual(masks.count, 3)
        XCTAssertEqual(masks[0].rect.y, 0.194, accuracy: 0.01)
        XCTAssertEqual(masks[2].rect.y, 0.474, accuracy: 0.01)
        XCTAssertTrue(masks.allSatisfy { $0.blur == true })
        XCTAssertLessThan(masks[0].sourceEnd, masks[1].sourceStart + 0.05)
        XCTAssertGreaterThan(masks[1].sourceEnd, 0.55)
    }

    func testRegionTrackerStartsANewTrackWhenTheLabelChanges() {
        let samples = [
            RegionSample(time: 0.0, regions: [DetectedRegion(rect: Rect2(x: 0.2, y: 0.2, width: 0.1, height: 0.05), label: "email")]),
            RegionSample(time: 0.3, regions: [DetectedRegion(rect: Rect2(x: 0.2, y: 0.2, width: 0.1, height: 0.05), label: "card")])
        ]
        let masks = RegionTracker.masks(takeID: UUID(), samples: samples)
        XCTAssertEqual(Set(masks.map(\.label)), ["email", "card"])
    }

    func testRedactionFindsCloudKeys() {
        let hits = RedactionScanner.scan("token ghp_abcdefghijklmnopqrstuv and AKIAIOSFODNN7EXAMPLE")
        XCTAssertTrue(hits.contains { $0.kind == .secret && $0.text.hasPrefix("ghp_") })
        XCTAssertTrue(hits.contains { $0.kind == .secret && $0.text.hasPrefix("AKIA") })
    }
}
