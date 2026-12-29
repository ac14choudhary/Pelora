import Foundation

public enum ExportFormat: String, Codable, Sendable, CaseIterable, Identifiable {
    case mp4
    case mov
    case gif

    public var id: String { rawValue }

    public var fileExtension: String { rawValue }
}

public enum ExportQuality: String, Codable, Sendable, CaseIterable, Identifiable {
    case draft
    case standard
    case high

    public var id: String { rawValue }

    /// Approximate bits per pixel for H.264 / HEVC planning.
    public var bitsPerPixel: Double {
        switch self {
        case .draft: return 0.06
        case .standard: return 0.12
        case .high: return 0.22
        }
    }
}

public struct ExportSpec: Equatable, Sendable, Codable {
    public var format: ExportFormat
    public var longEdge: Int
    public var fps: Int
    public var quality: ExportQuality
    public var copyToClipboard: Bool

    public init(
        format: ExportFormat = .mp4,
        longEdge: Int = 1920,
        fps: Int = 60,
        quality: ExportQuality = .high,
        copyToClipboard: Bool = false
    ) {
        self.format = format
        self.longEdge = longEdge
        self.fps = fps
        self.quality = quality
        self.copyToClipboard = copyToClipboard
    }

    public func canvas(aspect: AspectPreset) -> (width: Int, height: Int) {
        CanvasMath.size(aspect: aspect, longEdge: longEdge)
    }

    public func estimatedBitrate(aspect: AspectPreset) -> Int {
        let size = canvas(aspect: aspect)
        let pixels = Double(size.width * size.height)
        return Int(pixels * Double(fps) * quality.bitsPerPixel)
    }
}
