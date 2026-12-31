import XCTest
@testable import PeloraCore

final class PreviewViewportTests: XCTestCase {
    func testFitsTheSameStageAtEachDisplayScale() {
        let available = CGSize(width: 818, height: 460)
        let regular = PreviewViewport(available: available, aspect: .wide, displayScale: 1)
        let retina = PreviewViewport(available: available, aspect: .wide, displayScale: 2)
        XCTAssertEqual(regular.frame, retina.frame)
        XCTAssertEqual(retina.frame, CGRect(origin: .zero, size: available))
        for playing in [true, false] {
            XCTAssertEqual(regular.renderSize(playing: playing), available)
            XCTAssertEqual(retina.renderSize(playing: playing), CGSize(width: 1636, height: 920))
        }
    }

    func testResizeAndLetterboxingKeepEveryEdgeOnABackingPixel() {
        for aspect in AspectPreset.allCases {
            for scale in [CGFloat(1), 2] {
                let available = CGSize(width: 913.5, height: 535.5)
                let view = PreviewViewport(available: available, aspect: aspect, displayScale: scale)
                for edge in [view.frame.minX, view.frame.minY, view.frame.maxX, view.frame.maxY] {
                    XCTAssertEqual(edge * scale, (edge * scale).rounded())
                }
                XCTAssertEqual(view.frame.midX, available.width / 2, accuracy: 0.5 / scale)
                XCTAssertEqual(view.frame.midY, available.height / 2, accuracy: 0.5 / scale)
                XCTAssertEqual(view.pixels.width / view.pixels.height, aspect.ratio, accuracy: 0.005)
            }
        }
    }

    func testLargeStagesRestoreDetailOnPauseInEveryOrientation() {
        for aspect in AspectPreset.allCases {
            let view = PreviewViewport(available: CGSize(width: 2560, height: 2560), aspect: aspect, displayScale: 2)
            for playing in [true, false] {
                let size = view.renderSize(playing: playing)
                let budget: CGFloat = playing ? 1920 * 1080 : 3840 * 2160
                XCTAssertLessThanOrEqual(size.width * size.height, budget)
                XCTAssertGreaterThan(size.width * size.height, 0.998 * budget)
                XCTAssertEqual(size.width / size.height, aspect.ratio, accuracy: 0.002)
            }
        }
        let large = PreviewViewport(available: CGSize(width: 2560, height: 1440), aspect: .wide, displayScale: 2)
        XCTAssertEqual(large.renderSize(playing: false), CGSize(width: 3840, height: 2160))
        XCTAssertEqual(large.renderSize(playing: true), CGSize(width: 1920, height: 1080))
    }

    func testEmptyLayoutsAndMissingDisplayScale() {
        for size in [CGSize.zero, CGSize(width: -1, height: 42), CGSize(width: 3, height: CGFloat.nan)] {
            let view = PreviewViewport(available: size, aspect: .wide, displayScale: 2)
            XCTAssertEqual(view.frame, .zero)
            XCTAssertEqual(view.renderSize(playing: false), .zero)
        }
        let size = CGSize(width: 640, height: 360)
        XCTAssertEqual(PreviewViewport(available: size, aspect: .wide, displayScale: .nan).pixels, size)
    }

    func testPlaybackOnlyReducesResolutionUnderSustainedLoad() {
        let size = CGSize(width: 1920, height: 1080)
        var quality = PlaybackResolution()
        XCTAssertEqual(quality.size(for: size, playing: true), size)
        quality.record(renderTime: 0.08)
        for _ in 0..<11 { quality.record(renderTime: 0.010) }
        XCTAssertEqual(quality.size(for: size, playing: true), size)
        for _ in 0..<12 { quality.record(renderTime: 0.020) }
        XCTAssertEqual(quality.size(for: size, playing: true), CGSize(width: 1280, height: 720))
        for _ in 0..<12 { quality.record(renderTime: 0.020) }
        XCTAssertEqual(quality.size(for: size, playing: true), CGSize(width: 1024, height: 576))
        for _ in 0..<120 { quality.record(renderTime: 0.006) }
        XCTAssertEqual(quality.size(for: size, playing: true), CGSize(width: 1280, height: 720))
        XCTAssertEqual(quality.size(for: size, playing: false), size)
        XCTAssertEqual(quality.size(for: size, playing: true), size)
        for _ in 0..<12 { quality.record(renderTime: 0.020) }
        let resized = CGSize(width: 1600, height: 900)
        XCTAssertEqual(quality.size(for: resized, playing: true), resized)
    }
}
