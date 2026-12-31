import XCTest
@testable import PeloraCore

final class ProjectValidationTests: XCTestCase {
    func testRejectsDamagedTimelineAndUnexpectedPaths() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        var film = ProjectDocument()
        film.appendTake(Take(name: "Test", duration: 1, pixelWidth: 320, pixelHeight: 180, screenFile: "takes/video.mov"))
        XCTAssertNoThrow(try ProjectPackage.validate(film, in: root))
        for path in ["../side.mov", "/other.mov", "takes/../../file", "", "music/./file"] {
            XCTAssertThrowsError(try ProjectPackage.mediaURL(path, in: root))
        }
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("takes"), withDestinationURL: root.deletingLastPathComponent())
        XCTAssertThrowsError(try ProjectPackage.validate(film, in: root))
        film.takes[0].screenFile = "video.mov"
        film.timeline.clips.append(film.timeline.clips[0])
        XCTAssertThrowsError(try ProjectPackage.validate(film, in: root))
        film.timeline.clips.removeLast()
        film.timeline.clips[0].takeID = UUID()
        XCTAssertThrowsError(try ProjectPackage.validate(film, in: root))
    }

    func testGIFKeepsMovieSettingsAndRespectsQuality() throws {
        var spec = ExportSpec(format: .gif, fps: 60, quality: .high)
        XCTAssertEqual(spec.gifFrameRate, 15)
        spec.gifFPS = 12
        XCTAssertEqual(spec.gifFrameRate, 12)
        spec.quality = .draft
        XCTAssertEqual(spec.gifFrameRate, 10)
        spec.quality = .high
        let saved = try JSONDecoder().decode(ExportSpec.self, from: JSONEncoder().encode(spec))
        XCTAssertEqual(saved.gifFrameRate, 12)
        XCTAssertEqual(saved.fps, 60)
        let legacy = try JSONDecoder().decode(ExportSpec.self, from: Data(#"{"fps":10}"#.utf8))
        XCTAssertEqual(legacy.gifFrameRate, 10)
        XCTAssertThrowsError(try JSONDecoder().decode(ExportSpec.self, from: Data(#"{"longEdge":9223372036854775807}"#.utf8)))
    }
}
