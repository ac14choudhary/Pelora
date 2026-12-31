import XCTest
@testable import PeloraCore

final class ProjectAndSafetyTests: XCTestCase {
    func testProjectRoundTrip() throws {
        var document = ProjectDocument(name: "Checkout walkthrough")
        let take = Take(
            name: "Take 1",
            duration: 4,
            pixelWidth: 1440,
            pixelHeight: 900,
            screenFile: "takes/one/screen.mov",
            cursor: CursorTrack(
                samples: [CursorSample(time: 0, position: Vec2(x: 0.2, y: 0.3))],
                clicks: [ClickEvent(time: 1, position: Vec2(x: 0.2, y: 0.3), button: .left, isDown: true)]
            )
        )
        document.appendTake(take)
        document.style.aspect = .portrait
        let data = try ProjectDocument.encode(document)
        let decoded = try ProjectDocument.decode(data)
        XCTAssertEqual(decoded.name, "Checkout walkthrough")
        XCTAssertEqual(decoded.takes.count, 1)
        XCTAssertEqual(decoded.style.aspect, .portrait)
        XCTAssertFalse(decoded.zooms.isEmpty)
    }

    func testPackageWriteAndRead() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        var document = ProjectDocument(name: "Saved")
        document.appendTake(Take(name: "Take 1", duration: 1, pixelWidth: 10, pixelHeight: 10, screenFile: "screen.mov"))
        try ProjectPackage.write(document, to: directory)
        let loaded = try ProjectPackage.read(from: directory)
        XCTAssertEqual(loaded.name, "Saved")
        XCTAssertEqual(loaded.timeline.clips.count, 1)
        try FileManager.default.removeItem(at: directory)
    }

    func testRedactionFindsEmailAndCard() {
        let text = "Write to ayush@example.com or charge 4111 1111 1111 1111."
        let matches = RedactionScanner.scan(text)
        XCTAssertTrue(matches.contains { $0.kind == .email })
        XCTAssertTrue(matches.contains { $0.kind == .card })
        XCTAssertFalse(RedactionScanner.redacted(text).contains("ayush@example.com"))
    }

    func testNewFilmKeepsFullHDWithPortraitLookAndNonWideSources() {
        let look = LookPreset(name: "Phone", style: StageStyle(aspect: .vertical, padding: 0.18),
                              cursorStyle: CursorStyle(), finish: .standard,
                              export: ExportSpec(format: .mov, longEdge: 3840, fps: 30))
        for legacy in [false, true] {
            var document = ProjectDocument()
            document.applyLastLook(look, legacy: legacy)
            XCTAssertEqual(document.style.padding, 0.18)
            XCTAssertEqual(document.export.format, .mov)
            XCTAssertEqual(document.export.fps, 30)
            document.appendRecording(Take(name: "Device", duration: 2, pixelWidth: 1080, pixelHeight: 1920, screenFile: "phone.mov"))
            document.appendTake(Take(name: "Import", duration: 2, pixelWidth: 800, pixelHeight: 800, screenFile: "square.mov"))
            let size = document.export.canvas(aspect: document.style.aspect)
            XCTAssertEqual(size.width, 1920)
            XCTAssertEqual(size.height, 1080)
        }
    }

    func testSavedCanvasSurvivesRecordingAndImport() throws {
        var film = ProjectDocument(style: StageStyle(aspect: .square), export: ExportSpec(longEdge: 1280))
        film.appendRecording(Take(name: "Original", duration: 2, pixelWidth: 720, pixelHeight: 720, screenFile: "one.mov"))
        var opened = try ProjectDocument.decode(ProjectDocument.encode(film))
        opened.appendRecording(Take(name: "New take", duration: 1, pixelWidth: 1920, pixelHeight: 1080, screenFile: "two.mov"))
        opened.appendTake(Take(name: "Import", duration: 1, pixelWidth: 720, pixelHeight: 1280, screenFile: "phone.mov"))
        XCTAssertEqual(opened.style.aspect, .square)
        XCTAssertEqual(opened.export.longEdge, 1280)
    }

    func testCanvasSizesAreEven() {
        for aspect in AspectPreset.allCases {
            let size = CanvasMath.size(aspect: aspect, longEdge: 1920)
            XCTAssertEqual(size.width % 2, 0)
            XCTAssertEqual(size.height % 2, 0)
        }
        let portrait = CanvasMath.size(aspect: .portrait, longEdge: 1920)
        XCTAssertEqual(portrait.height, 1920)
        XCTAssertEqual(portrait.width, 1536)
    }

    func testWallpaperRenderHasExpectedByteCount() {
        let pixels = WallpaperLibrary.render(id: "linen", width: 8, height: 4)
        XCTAssertEqual(pixels.count, 8 * 4 * 4)
        XCTAssertEqual(pixels[3], 255)
    }

    func testExportBitrateGrowsWithQuality() {
        let draft = ExportSpec(longEdge: 1920, fps: 30, quality: .draft)
        let high = ExportSpec(longEdge: 1920, fps: 30, quality: .high)
        XCTAssertGreaterThan(high.estimatedBitrate(aspect: .wide), draft.estimatedBitrate(aspect: .wide))
    }
}
