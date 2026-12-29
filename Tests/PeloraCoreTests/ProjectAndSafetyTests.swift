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
