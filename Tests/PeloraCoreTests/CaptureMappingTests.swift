import XCTest
@testable import PeloraCore

final class CaptureMappingTests: XCTestCase {
    func testRetinaScaleDoesNotChangeNormalizedPointer() {
        let origin = Vec2(x: 0, y: 0)
        let pointSize = Size2(width: 1440, height: 900)
        let location = Vec2(x: 720, y: 450)
        let normalized = CaptureMapping.normalizedPointer(
            location: location,
            captureOrigin: origin,
            captureSize: pointSize
        )
        XCTAssertEqual(normalized.x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(normalized.y, 0.5, accuracy: 0.0001)

        let pixels = CaptureMapping.evenPixelSize(pointSize: pointSize, scale: 2)
        XCTAssertEqual(pixels.width, 2880)
        XCTAssertEqual(pixels.height, 1800)
    }

    func testSecondaryDisplayNegativeOrigin() {
        let origin = Vec2(x: -1920, y: 120)
        let size = Size2(width: 1920, height: 1080)
        let topLeft = CaptureMapping.normalizedPointer(
            location: Vec2(x: -1920, y: 120),
            captureOrigin: origin,
            captureSize: size
        )
        XCTAssertEqual(topLeft.x, 0, accuracy: 0.0001)
        XCTAssertEqual(topLeft.y, 0, accuracy: 0.0001)

        let bottomRight = CaptureMapping.normalizedPointer(
            location: Vec2(x: -1, y: 1199),
            captureOrigin: origin,
            captureSize: size
        )
        XCTAssertEqual(bottomRight.x, 1919.0 / 1920.0, accuracy: 0.0001)
        XCTAssertEqual(bottomRight.y, 1079.0 / 1080.0, accuracy: 0.0001)
    }

    func testPointerOutsideCaptureIsClamped() {
        let point = CaptureMapping.normalizedPointer(
            location: Vec2(x: -40, y: 5000),
            captureOrigin: Vec2(x: 0, y: 0),
            captureSize: Size2(width: 100, height: 100)
        )
        XCTAssertEqual(point.x, 0, accuracy: 0.0001)
        XCTAssertEqual(point.y, 1, accuracy: 0.0001)
    }

    func testAppKitAreaRectFlipsIntoCaptureSpace() {
        let appKit = Rect2(x: 100, y: 50, width: 400, height: 200)
        let capture = CaptureMapping.captureRectFromAppKit(appKit, displayHeight: 900)
        XCTAssertEqual(capture.x, 100, accuracy: 0.0001)
        XCTAssertEqual(capture.y, 650, accuracy: 0.0001)
        XCTAssertEqual(capture.width, 400, accuracy: 0.0001)
        XCTAssertEqual(capture.height, 200, accuracy: 0.0001)

        let global = CaptureMapping.globalOrigin(
            displayOrigin: Vec2(x: -1920, y: 0),
            localRect: capture
        )
        XCTAssertEqual(global.x, -1820, accuracy: 0.0001)
        XCTAssertEqual(global.y, 650, accuracy: 0.0001)
    }
}
