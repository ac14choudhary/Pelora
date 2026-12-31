import Foundation

public enum ProResProfile: String, Codable, Sendable, CaseIterable, Identifiable {
    case lt
    case standard
    case hq
    case fourFourFour

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .lt: return "422 LT"
        case .standard: return "422"
        case .hq: return "422 HQ"
        case .fourFourFour: return "4444"
        }
    }

    public var keepsAlpha: Bool { self == .fourFourFour }
}

public enum ExportFormat: String, Codable, Sendable, CaseIterable, Identifiable {
    case mp4
    case mov
    case gif
    case prores

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .mp4: return "mp4"
        case .mov, .prores: return "mov"
        case .gif: return "gif"
        }
    }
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
    public var proresProfile: ProResProfile
    /// Zero repeats indefinitely, positive values are extra plays after the first.
    public var gifRepeats: Int = 0
    /// Keep the movie rate intact when switching between GIF and video.
    public var gifFPS: Int?
    public var gifFrameRate: Int {
        min(max(gifFPS ?? fps, 8), quality == .draft ? 10 : 15)
    }

    public init(
        format: ExportFormat = .mp4,
        longEdge: Int = 1920,
        fps: Int = 60,
        quality: ExportQuality = .high,
        copyToClipboard: Bool = false,
        proresProfile: ProResProfile = .standard
    ) {
        self.format = format
        self.longEdge = longEdge
        self.fps = fps
        self.quality = quality
        self.copyToClipboard = copyToClipboard
        self.proresProfile = proresProfile
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        gifFPS = try container.decodeIfPresent(Int.self, forKey: .gifFPS)
        gifRepeats = try container.decodeIfPresent(Int.self, forKey: .gifRepeats) ?? 0
        format = try container.decodeIfPresent(ExportFormat.self, forKey: .format) ?? .mp4
        longEdge = try container.decodeIfPresent(Int.self, forKey: .longEdge) ?? 1920
        fps = try container.decodeIfPresent(Int.self, forKey: .fps) ?? 60
        guard (2...16_384).contains(longEdge), (1...240).contains(fps) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                debugDescription: "Invalid film dimensions or frame rate."))
        }
        quality = try container.decodeIfPresent(ExportQuality.self, forKey: .quality) ?? .high
        copyToClipboard = try container.decodeIfPresent(Bool.self, forKey: .copyToClipboard) ?? false
        proresProfile = try container.decodeIfPresent(ProResProfile.self, forKey: .proresProfile) ?? .standard
    }

    public func estimatedBytes(aspect: AspectPreset, duration: Double) -> Int {
        let seconds = max(duration, 0)
        switch format {
        case .gif:
            let size = canvas(aspect: aspect)
            return Int(Double(size.width * size.height) * seconds * 1.4)
        case .prores:
            let size = canvas(aspect: aspect)
            let rate: Double
            switch proresProfile {
            case .lt: rate = 0.35
            case .standard: rate = 0.55
            case .hq: rate = 0.8
            case .fourFourFour: rate = 1.1
            }
            return Int(Double(size.width * size.height) * Double(fps) * seconds * rate / 8)
        case .mp4, .mov:
            return Int(Double(estimatedBitrate(aspect: aspect)) * seconds / 8)
        }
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
