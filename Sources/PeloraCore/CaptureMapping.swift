import Foundation

/// Maps pointer events and AppKit rectangles into the capture space used by
/// ScreenCaptureKit: origin at the top-left of the captured display, window, or area.
public enum CaptureMapping {
    /// Normalize a Quartz global pointer location into 0...1 capture space.
    /// Locations and sizes are in points, so Retina scale does not change the result.
    public static func normalizedPointer(
        location: Vec2,
        captureOrigin: Vec2,
        captureSize: Size2
    ) -> Vec2 {
        let width = max(captureSize.width, 1)
        let height = max(captureSize.height, 1)
        return Vec2(
            x: clamp((location.x - captureOrigin.x) / width),
            y: clamp((location.y - captureOrigin.y) / height)
        )
    }

    /// Convert an AppKit display-local rectangle (bottom-left origin) into
    /// ScreenCaptureKit display-local coordinates (top-left origin).
    public static func captureRectFromAppKit(_ rect: Rect2, displayHeight: Double) -> Rect2 {
        Rect2(
            x: rect.x,
            y: displayHeight - rect.y - rect.height,
            width: rect.width,
            height: rect.height
        )
    }

    /// Global Quartz origin of a display-local capture rectangle.
    public static func globalOrigin(displayOrigin: Vec2, localRect: Rect2) -> Vec2 {
        Vec2(x: displayOrigin.x + localRect.x, y: displayOrigin.y + localRect.y)
    }

    /// Even pixel dimensions for a point size and backing scale.
    public static func evenPixelSize(pointSize: Size2, scale: Double) -> (width: Int, height: Int) {
        let scale = max(scale, 1)
        let width = max(Int((pointSize.width * scale).rounded()), 2) & ~1
        let height = max(Int((pointSize.height * scale).rounded()), 2) & ~1
        return (width, height)
    }

    private static func clamp(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }
}
