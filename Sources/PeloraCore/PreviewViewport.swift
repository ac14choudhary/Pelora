import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Fit the editor canvas to the actual backing pixels, independently of the
/// resolution chosen for export. Keep one scale for screen content and overlays.
public struct PreviewViewport: Sendable, Equatable {
    public let frame: CGRect
    public let pixels: CGSize

    public init(available: CGSize, aspect: AspectPreset, displayScale: CGFloat) {
        let scale = displayScale.isFinite ? max(1, displayScale) : 1
        guard available.width.isFinite, available.height.isFinite,
              available.width > 0, available.height > 0 else {
            frame = .zero
            pixels = .zero
            return
        }
        let width = (available.width * scale).rounded()
        let height = (available.height * scale).rounded()
        let ratio = CGFloat(aspect.ratio)
        let fitted = CGSize(width: min(width, height * ratio).rounded(),
                            height: min(height, width / ratio).rounded())
        pixels = fitted
        // A centered frame can otherwise start on half a backing pixel.
        frame = CGRect(x: ((width - fitted.width) * 0.5).rounded(.down) / scale,
                       y: ((height - fitted.height) * 0.5).rounded(.down) / scale,
                       width: fitted.width / scale, height: fitted.height / scale)
    }

    public func renderSize(playing: Bool) -> CGSize {
        // Bound work on very large monitors by pixel count, so tall and square
        // films have the same budget. Restore full detail as soon as playback stops.
        let budget: CGFloat = playing ? 1920 * 1080 : 3840 * 2160
        return Self.fit(pixels, budget: budget)
    }

    fileprivate static func fit(_ pixels: CGSize, budget: CGFloat) -> CGSize {
        guard pixels.width * pixels.height > budget else { return pixels }
        let ratio = sqrt(budget / (pixels.width * pixels.height))
        return CGSize(width: (pixels.width * ratio).rounded(.down),
                      height: (pixels.height * ratio).rounded(.down))
    }
}

/// Only live playback can trade detail for cadence. Measure a short burst
/// before stepping down and require sustained headroom to step back up.
public struct PlaybackResolution: Sendable {
    private var fullSize = CGSize.zero
    private var level = 0
    private var frames = 0
    private var slow = 0
    private var fast = 0
    private var spareWindows = 0

    public init() {}

    public mutating func size(for requested: CGSize, playing: Bool) -> CGSize {
        if !playing || requested != fullSize {
            self = PlaybackResolution()
            if playing { fullSize = requested }
        }
        switch level {
        case 1: return PreviewViewport.fit(requested, budget: 1280 * 720)
        case 2: return PreviewViewport.fit(requested, budget: 1024 * 576)
        default: return requested
        }
    }

    public mutating func record(renderTime: TimeInterval) {
        guard fullSize != .zero else { return }
        // Reserve two milliseconds of the 60 Hz interval for presentation.
        frames += 1
        if renderTime > 1.0 / 60 - 0.002 { slow += 1 }
        if renderTime < 0.007 { fast += 1 }
        guard frames == 12 else { return }
        spareWindows = slow == 0 && fast >= 10 ? spareWindows + 1 : 0
        if slow >= 4 {
            level = min(2, level + 1)
        } else if spareWindows == 10 {
            level = max(0, level - 1)
            spareWindows = 0
        }
        fast = 0
        frames = 0
        slow = 0
    }
}
