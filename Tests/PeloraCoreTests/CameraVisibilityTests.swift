import XCTest
@testable import PeloraCore

final class CameraVisibilityTests: XCTestCase {
    private func take() -> Take {
        Take(name: "Talk", duration: 2, pixelWidth: 1280, pixelHeight: 720,
             screenFile: "screen.mov", cameraFile: "camera.mov")
    }

    func testCameraRecordingShowsEvenWhenThePreviousLookHidIt() throws {
        var film = ProjectDocument()
        film.style.webcam.visible = false
        film.appendTake(take())
        let older = try ProjectDocument.decode(ProjectDocument.encode(film))
        XCTAssertNil(older.takes[0].cameraVisible)
        film.appendRecording(take())
        let saved = try ProjectDocument.decode(ProjectDocument.encode(film))
        XCTAssertFalse(saved.showsCamera(for: saved.takes[0], atOutputTime: 0))
        XCTAssertTrue(saved.showsCamera(for: saved.takes[1], atOutputTime: 2))
        XCTAssertFalse(saved.style.webcam.visible)
    }

    func testVisibilityFollowsTheRecordingThroughCutsAndStages() throws {
        var film = ProjectDocument()
        film.appendRecording(take())
        _ = film.timeline.split(atOutputTime: 1)
        film.takes[0].cameraVisible = false
        let saved = try ProjectDocument.decode(ProjectDocument.encode(film))
        for stage in CameraStage.allCases {
            film = saved
            var finish = film.resolvedFinish
            finish.cameraStage = stage
            film.finish = finish
            for time in [0.25, 1.25] {
                let moment = try XCTUnwrap(film.timeline.locate(outputTime: time))
                let recorded = try XCTUnwrap(film.take(id: moment.clip.takeID))
                XCTAssertFalse(film.showsCamera(for: recorded, atOutputTime: time))
            }
        }
    }

    func testLegacyLayoutsAndScreenOnlyTakes() {
        var film = ProjectDocument()
        film.appendTake(take())
        let hidden = WebcamLayout(visible: false)
        film.layouts = [LayoutSegment(outputStart: 0, outputEnd: 1, webcam: hidden, stage: .overlay)]
        XCTAssertFalse(film.showsCamera(for: film.takes[0], atOutputTime: 0.5))
        XCTAssertTrue(film.showsCamera(for: film.takes[0], atOutputTime: 1.5))
        film.layouts[0].stage = .split
        XCTAssertTrue(film.showsCamera(for: film.takes[0], atOutputTime: 0.5))
        var screenOnly = take()
        screenOnly.cameraFile = nil
        film.appendRecording(screenOnly)
        XCTAssertNil(film.takes[1].cameraVisible)
        XCTAssertFalse(film.showsCamera(for: film.takes[1], atOutputTime: 2.5))
    }
}
