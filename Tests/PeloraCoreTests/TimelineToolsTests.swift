import XCTest
@testable import PeloraCore

final class TimelineToolsTests: XCTestCase {
    func testZoomAroundPlayheadAndFollowAcrossEnds() {
        var view = TimelineViewport()
        view.zoom(to: 4, around: 0.5)
        XCTAssertEqual(view.start, 0.375)
        XCTAssertEqual(view.width, 0.25)
        view.reveal(0.60)
        XCTAssertEqual(view.start, 0.375)
        view.reveal(0.91)
        XCTAssertEqual(view.start, 0.75)
        view.zoom(to: 42, around: 0)
        XCTAssertEqual(view.scale, 16)
        XCTAssertEqual(view.start, 0)
        view.zoom(to: 0, around: 0.92)
        XCTAssertEqual(view, TimelineViewport())
    }

    func testSpeedChangeFollowsRepeatedSourceAndRemapsOutputCues() {
        let take = UUID()
        let a = Clip(takeID: take, sourceStart: 0, sourceEnd: 4)
        let b = Clip(takeID: take, sourceStart: 0, sourceEnd: 4, speed: 2)
        var film = ProjectDocument(timeline: Timeline(clips: [a, b]))
        film.layouts = [LayoutSegment(outputStart: 1, outputEnd: 5, webcam: WebcamLayout())]
        film.finish = FilmFinish(flags: [1, 4, 5, 6])
        let moved = film.changeSpeeds(of: [a.id, b.id], to: 4, playhead: 5.5)
        XCTAssertEqual(moved, 1.75)
        XCTAssertEqual(film.timeline.locate(outputTime: moved)?.clip.id, b.id)
        XCTAssertEqual(film.timeline.locate(outputTime: moved)?.sourceTime, 3)
        XCTAssertEqual(film.layouts[0].outputStart, 0.25)
        XCTAssertEqual(film.layouts[0].outputEnd, 1.5)
        XCTAssertEqual(film.resolvedFinish.flags, [0.25, 1, 1.5, 2])
    }

    func testSeparateSourceLevelsStayWithFilm() throws {
        let legacy = try JSONDecoder().decode(FilmFinish.self, from: Data("{}".utf8))
        XCTAssertEqual(legacy.videoVolume, 1)
        XCTAssertEqual(legacy.microphoneVolume, 1)
        let mix = FilmFinish(microphoneVolume: 0.8, videoVolume: 0)
        let data = try JSONEncoder().encode(mix)
        XCTAssertEqual(try JSONDecoder().decode(FilmFinish.self, from: data), mix)
        XCTAssertEqual(legacy.preservingProjectState(from: mix), mix)
        XCTAssertEqual(mix.preservingProjectState(from: .standard), .standard)
    }

    func testGuideAndRepeatCompatibility() throws {
        let legacy = ProjectDocument()
        let data = try JSONEncoder().encode(legacy)
        var film = try JSONDecoder().decode(ProjectDocument.self, from: data)
        XCTAssertNil(film.style.framingGuide)
        XCTAssertEqual(try JSONDecoder().decode(ExportSpec.self, from: Data("{}".utf8)).gifRepeats, 0)
        for guide in FramingGuide.allCases {
            let rect = guide.safeArea
            XCTAssertTrue(rect.x > 0 && rect.y > 0 && rect.x + rect.width < 1 && rect.y + rect.height < 1)
            film.style.framingGuide = guide
            film.export.gifRepeats = 2
            let encoded = try ProjectDocument.encode(film)
            XCTAssertEqual(try ProjectDocument.decode(encoded), film)
        }
    }

    func testLookPreservesPrivacyAndTimelineData() {
        let camera = UUID()
        let active = FilmFinish(musicFile: "local.m4a", flags: [3], hideSensitive: true, faceBlurTakes: [camera])
        let look = FilmFinish(cursorGlyph: .dart, musicFile: "other.m4a", flags: [12])
        let result = look.preservingProjectState(from: active)
        XCTAssertEqual(result.cursorGlyph, .dart)
        XCTAssertEqual(result.musicFile, "local.m4a")
        XCTAssertEqual(result.flags, [3])
        XCTAssertTrue(result.hideSensitive)
        XCTAssertEqual(result.faceBlurTakes, [camera])
        let clean = active.preservingProjectState(from: .standard)
        XCTAssertTrue(clean.flags.isEmpty && clean.faceBlurTakes.isEmpty && clean.musicFile == nil)
    }
}
