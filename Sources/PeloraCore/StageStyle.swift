import Foundation

public enum AspectPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case wide
    case vertical
    case square
    case portrait
    case classic
    case tall

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .wide: return "16:9"
        case .vertical: return "9:16"
        case .square: return "1:1"
        case .portrait: return "4:5"
        case .classic: return "4:3"
        case .tall: return "3:4"
        }
    }

    public var ratio: Double {
        switch self {
        case .wide: return 16.0 / 9.0
        case .vertical: return 9.0 / 16.0
        case .square: return 1
        case .portrait: return 4.0 / 5.0
        case .classic: return 4.0 / 3.0
        case .tall: return 3.0 / 4.0
        }
    }
}

public struct RGBAColor: Equatable, Sendable, Codable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public static let ink = RGBAColor(r: 0.10, g: 0.09, b: 0.08)
    public static let paper = RGBAColor(r: 0.96, g: 0.94, b: 0.90)
    public static let lagoon = RGBAColor(r: 0.12, g: 0.37, b: 0.38)
    public static let clay = RGBAColor(r: 0.77, g: 0.42, b: 0.23)
}

public enum BackgroundKind: String, Codable, Sendable, CaseIterable {
    case solid
    case gradient
    case generated
    case motion
    case image
}

public struct BackgroundStyle: Equatable, Sendable, Codable {
    public var kind: BackgroundKind
    public var solid: RGBAColor
    public var gradientStart: RGBAColor
    public var gradientEnd: RGBAColor
    public var generatedID: String
    public var imageFile: String?
    // Optional so projects and saved looks from before Motion still decode.
    public var motion: MotionBackground?

    public init(
        kind: BackgroundKind = .generated,
        solid: RGBAColor = .paper,
        gradientStart: RGBAColor = RGBAColor(r: 0.93, g: 0.90, b: 0.84),
        gradientEnd: RGBAColor = RGBAColor(r: 0.78, g: 0.86, b: 0.84),
        generatedID: String = "coast",
        imageFile: String? = nil,
        motion: MotionBackground? = nil
    ) {
        self.kind = kind
        self.solid = solid
        self.gradientStart = gradientStart
        self.gradientEnd = gradientEnd
        self.generatedID = generatedID
        self.imageFile = imageFile
        self.motion = motion
    }
}

public enum WebcamCorner: String, Codable, Sendable, CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight
}

public enum WebcamShape: String, Codable, Sendable, CaseIterable {
    case circle, rounded, square
}

public struct WebcamLayout: Equatable, Sendable, Codable {
    public var visible: Bool
    public var corner: WebcamCorner
    public var size: Double
    public var shape: WebcamShape
    public var mirrored: Bool
    public var shrinkWhileZoomed: Bool

    public init(
        visible: Bool = true,
        corner: WebcamCorner = .bottomRight,
        size: Double = 0.22,
        shape: WebcamShape = .circle,
        mirrored: Bool = true,
        shrinkWhileZoomed: Bool = true
    ) {
        self.visible = visible
        self.corner = corner
        self.size = size
        self.shape = shape
        self.mirrored = mirrored
        self.shrinkWhileZoomed = shrinkWhileZoomed
    }
}

/// Editorial composition aids. These are conservative estimates. The viewer’s
/// app, device and caption length all affect which controls cover the picture.
public enum FramingGuide: String, Codable, CaseIterable, Sendable {
    case standard = "General"
    case reels = "Instagram Reels"
    case shorts = "YouTube Shorts"
    case tiktok = "TikTok"

    public var safeArea: Rect2 {
        switch self {
        case .standard: Rect2(x: 0.05, y: 0.12, width: 0.90, height: 0.70)
        case .reels: Rect2(x: 0.06, y: 0.14, width: 0.80, height: 0.56)
        case .shorts: Rect2(x: 0.06, y: 0.10, width: 0.76, height: 0.68)
        case .tiktok: Rect2(x: 0.06, y: 0.12, width: 0.74, height: 0.62)
        }
    }
}

public struct StageStyle: Equatable, Sendable, Codable {
    public var aspect: AspectPreset
    public var framingGuide: FramingGuide?
    public var background: BackgroundStyle
    public var padding: Double
    public var cornerRadius: Double
    public var shadow: Double
    public var inset: Double
    public var webcam: WebcamLayout
    public var showShortcuts: Bool
    public var showCaptions: Bool

    public init(
        aspect: AspectPreset = .wide,
        background: BackgroundStyle = BackgroundStyle(),
        padding: Double = 0.12,
        cornerRadius: Double = 0.028,
        shadow: Double = 0.65,
        inset: Double = 0,
        webcam: WebcamLayout = WebcamLayout(),
        showShortcuts: Bool = true,
        showCaptions: Bool = true
    ) {
        self.aspect = aspect
        self.background = background
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.shadow = shadow
        self.inset = inset
        self.webcam = webcam
        self.showShortcuts = showShortcuts
        self.showCaptions = showCaptions
    }
}

public enum SplitAxis: String, Codable, Sendable, CaseIterable, Identifiable {
    case sideBySide
    case stacked

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .sideBySide: return "Side by side"
        case .stacked: return "Stacked"
        }
    }
}

public struct LayoutSegment: Equatable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var outputStart: Double
    public var outputEnd: Double
    public var webcam: WebcamLayout
    public var stage: CameraStage?
    public var splitAxis: SplitAxis?

    public init(
        id: UUID = UUID(),
        outputStart: Double,
        outputEnd: Double,
        webcam: WebcamLayout,
        stage: CameraStage? = nil,
        splitAxis: SplitAxis? = nil
    ) {
        self.id = id
        self.outputStart = outputStart
        self.outputEnd = outputEnd
        self.webcam = webcam
        self.stage = stage
        self.splitAxis = splitAxis
    }
}

public enum CanvasMath {
    /// Output pixel size for an aspect preset and a target short or long edge.
    public static func size(aspect: AspectPreset, longEdge: Int) -> (width: Int, height: Int) {
        let edge = max(longEdge, 2)
        switch aspect {
        case .wide:
            return (even(edge), even(Int((Double(edge) / aspect.ratio).rounded())))
        case .vertical:
            return (even(Int((Double(edge) * aspect.ratio).rounded())), even(edge))
        case .square:
            return (even(edge), even(edge))
        case .portrait, .tall:
            return (even(Int((Double(edge) * aspect.ratio).rounded())), even(edge))
        case .classic:
            return (even(edge), even(Int((Double(edge) / aspect.ratio).rounded())))
        }
    }

    public static func even(_ value: Int) -> Int {
        value - (value % 2)
    }
}
