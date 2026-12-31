import Foundation

public enum CursorGlyph: String, Codable, Sendable, CaseIterable, Identifiable {
    case arrow
    case roundedArrow
    case dot
    case ring
    case pointer
    case outlineArrow
    case filledArrow
    case dart
    case pen
    case textBeam
    case crosshair
    case precision
    case touch

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .arrow: return "Classic arrow"
        case .roundedArrow: return "Rounded arrow"
        case .dot: return "Dot"
        case .ring: return "Ring"
        case .pointer: return "Hand"
        case .outlineArrow: return "Outlined arrow"
        case .filledArrow: return "Filled arrow"
        case .dart: return "Dart"
        case .pen: return "Pen"
        case .textBeam: return "Text beam"
        case .crosshair: return "Crosshair"
        case .precision: return "Precision"
        case .touch: return "Touch"
        }
    }
}

public enum ClickMark: String, Codable, Sendable, CaseIterable, Identifiable {
    case ring
    case ripple
    case shockwave
    case spotlight

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .ring: return "Ring"
        case .ripple: return "Ripple"
        case .shockwave: return "Shockwave"
        case .spotlight: return "Highlight"
        }
    }
}

public enum CameraStage: String, Codable, Sendable, CaseIterable, Identifiable {
    case overlay
    case split
    case full

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .overlay: return "Corner"
        case .split: return "Split"
        case .full: return "Camera only"
        }
    }
}

public enum CameraLook: String, Codable, Sendable, CaseIterable, Identifiable {
    case natural
    case warm
    case cool
    case mono

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .natural: return "Natural"
        case .warm: return "Warm"
        case .cool: return "Cool"
        case .mono: return "Mono"
        }
    }
}

public enum AnnotationKind: String, Codable, Sendable, CaseIterable, Identifiable {
    case arrow
    case label

    public var id: String { rawValue }
}

public struct FilmAnnotation: Equatable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var takeID: UUID
    public var sourceStart: Double
    public var sourceEnd: Double
    public var kind: AnnotationKind
    public var start: Vec2
    public var end: Vec2
    public var text: String

    public init(
        id: UUID = UUID(),
        takeID: UUID,
        sourceStart: Double,
        sourceEnd: Double,
        kind: AnnotationKind,
        start: Vec2,
        end: Vec2,
        text: String = ""
    ) {
        self.id = id
        self.takeID = takeID
        self.sourceStart = sourceStart
        self.sourceEnd = sourceEnd
        self.kind = kind
        self.start = start
        self.end = end
        self.text = text
    }

    public func contains(sourceTime: Double) -> Bool {
        sourceTime >= sourceStart && sourceTime <= sourceEnd
    }
}

/// Look and mix choices added after the first project format.
/// Stored separately so older films still open.
public struct FilmFinish: Equatable, Sendable, Codable {
    public var cursorGlyph: CursorGlyph
    public var clickMark: ClickMark
    public var loopCursor: Bool
    public var hideCursorNearEnd: Bool
    public var freezeCursorAtEnd: Bool
    public var crop: Rect2
    public var captionScale: Double
    public var captionAtTop: Bool
    public var captionColor: RGBAColor
    public var deviceFrame: Bool
    public var cameraStage: CameraStage
    public var musicFile: String?
    public var microphoneVolume: Double
    public var videoVolume: Double
    public var musicVolume: Double
    public var cleanVoice: Bool
    public var clickSounds: Bool
    public var shadowSoftness: Double
    public var shadowAngle: Double
    public var shadowDistance: Double
    public var backgroundBlur: Double
    public var flags: [Double]
    public var smoothClips: [UUID: Bool]
    public var shortcutScale: Double
    public var hiddenShortcuts: [String]
    public var instantZoom: Bool
    public var focusGlass: Bool
    public var cameraDelay: Double
    public var cameraCutout: Bool
    public var cameraLook: CameraLook
    public var cameraLookStrength: Double
    public var cameraSharpen: Double
    public var fadeCursorWhileTyping: Bool
    public var cursorTilt: Bool
    public var socialGuide: Bool
    public var annotations: [FilmAnnotation]
    public var playhead: Double
    public var hideDesktopIcons: Bool
    public var excludeNotifications: Bool
    public var loupeSize: Double
    public var loupeStrength: Double
    public var clickScale: Double
    public var clickTint: RGBAColor
    public var shortcutAtTop: Bool
    public var shortcutKeycaps: Bool
    public var splitAxis: SplitAxis
    public var hideSensitive: Bool
    public var faceBlurTakes: [UUID]
    public var transparentBackdrop: Bool
    public var cursorFill: RGBAColor
    public var cursorOutline: RGBAColor
    public var cursorPaint: CursorFill
    public var cursorShadow: Bool
    public var cursorShadowStrength: Double
    public var cursorPress: Bool
    public var trailLength: Int
    public var cursorSpotlight: Bool
    public var spotlightRadius: Double
    public var autoCursorKind: Bool

    public init(
        cursorGlyph: CursorGlyph = .arrow,
        clickMark: ClickMark = .ring,
        loopCursor: Bool = false,
        hideCursorNearEnd: Bool = false,
        freezeCursorAtEnd: Bool = false,
        crop: Rect2 = .unit,
        captionScale: Double = 1,
        captionAtTop: Bool = false,
        captionColor: RGBAColor = .paper,
        deviceFrame: Bool = false,
        cameraStage: CameraStage = .overlay,
        musicFile: String? = nil,
        microphoneVolume: Double = 1,
        videoVolume: Double = 1,
        musicVolume: Double = 0.22,
        cleanVoice: Bool = false,
        clickSounds: Bool = false,
        shadowSoftness: Double = 0.55,
        shadowAngle: Double = 90,
        shadowDistance: Double = 10,
        backgroundBlur: Double = 0,
        flags: [Double] = [],
        smoothClips: [UUID: Bool] = [:],
        shortcutScale: Double = 1,
        hiddenShortcuts: [String] = [],
        instantZoom: Bool = false,
        focusGlass: Bool = false,
        cameraDelay: Double = 0,
        cameraCutout: Bool = false,
        cameraLook: CameraLook = .natural,
        cameraLookStrength: Double = 0.7,
        cameraSharpen: Double = 0,
        fadeCursorWhileTyping: Bool = true,
        cursorTilt: Bool = true,
        socialGuide: Bool = false,
        annotations: [FilmAnnotation] = [],
        playhead: Double = 0,
        hideDesktopIcons: Bool = false,
        excludeNotifications: Bool = true,
        loupeSize: Double = 0.28,
        loupeStrength: Double = 2.2,
        clickScale: Double = 1,
        clickTint: RGBAColor = .clay,
        shortcutAtTop: Bool = false,
        shortcutKeycaps: Bool = true,
        splitAxis: SplitAxis = .sideBySide,
        hideSensitive: Bool = false,
        faceBlurTakes: [UUID] = [],
        transparentBackdrop: Bool = false,
        cursorFill: RGBAColor = RGBAColor(r: 0.995, g: 0.992, b: 0.986),
        cursorOutline: RGBAColor = .ink,
        cursorPaint: CursorFill = .filled,
        cursorShadow: Bool = true,
        cursorShadowStrength: Double = 0.45,
        cursorPress: Bool = true,
        trailLength: Int = 3,
        cursorSpotlight: Bool = false,
        spotlightRadius: Double = 0.16,
        autoCursorKind: Bool = true
    ) {
        self.cursorGlyph = cursorGlyph
        self.clickMark = clickMark
        self.loopCursor = loopCursor
        self.hideCursorNearEnd = hideCursorNearEnd
        self.freezeCursorAtEnd = freezeCursorAtEnd
        self.crop = crop
        self.captionScale = captionScale
        self.captionAtTop = captionAtTop
        self.captionColor = captionColor
        self.deviceFrame = deviceFrame
        self.cameraStage = cameraStage
        self.musicFile = musicFile
        self.microphoneVolume = microphoneVolume
        self.videoVolume = videoVolume
        self.musicVolume = musicVolume
        self.cleanVoice = cleanVoice
        self.clickSounds = clickSounds
        self.shadowSoftness = shadowSoftness
        self.shadowAngle = shadowAngle
        self.shadowDistance = shadowDistance
        self.backgroundBlur = backgroundBlur
        self.flags = flags
        self.smoothClips = smoothClips
        self.shortcutScale = shortcutScale
        self.hiddenShortcuts = hiddenShortcuts
        self.instantZoom = instantZoom
        self.focusGlass = focusGlass
        self.cameraDelay = cameraDelay
        self.cameraCutout = cameraCutout
        self.cameraLook = cameraLook
        self.cameraLookStrength = cameraLookStrength
        self.cameraSharpen = cameraSharpen
        self.fadeCursorWhileTyping = fadeCursorWhileTyping
        self.cursorTilt = cursorTilt
        self.socialGuide = socialGuide
        self.annotations = annotations
        self.playhead = playhead
        self.hideDesktopIcons = hideDesktopIcons
        self.excludeNotifications = excludeNotifications
        self.loupeSize = loupeSize
        self.loupeStrength = loupeStrength
        self.clickScale = clickScale
        self.clickTint = clickTint
        self.shortcutAtTop = shortcutAtTop
        self.shortcutKeycaps = shortcutKeycaps
        self.splitAxis = splitAxis
        self.hideSensitive = hideSensitive
        self.faceBlurTakes = faceBlurTakes
        self.transparentBackdrop = transparentBackdrop
        self.cursorFill = cursorFill
        self.cursorOutline = cursorOutline
        self.cursorPaint = cursorPaint
        self.cursorShadow = cursorShadow
        self.cursorShadowStrength = cursorShadowStrength
        self.cursorPress = cursorPress
        self.trailLength = trailLength
        self.cursorSpotlight = cursorSpotlight
        self.spotlightRadius = spotlightRadius
        self.autoCursorKind = autoCursorKind
    }

    public static let standard = FilmFinish()

    public func smoothingEnabled(for clipID: UUID) -> Bool {
        smoothClips[clipID] ?? true
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = FilmFinish.standard
        cursorGlyph = try container.decodeIfPresent(CursorGlyph.self, forKey: .cursorGlyph) ?? fallback.cursorGlyph
        clickMark = try container.decodeIfPresent(ClickMark.self, forKey: .clickMark) ?? fallback.clickMark
        loopCursor = try container.decodeIfPresent(Bool.self, forKey: .loopCursor) ?? fallback.loopCursor
        hideCursorNearEnd = try container.decodeIfPresent(Bool.self, forKey: .hideCursorNearEnd) ?? fallback.hideCursorNearEnd
        freezeCursorAtEnd = try container.decodeIfPresent(Bool.self, forKey: .freezeCursorAtEnd) ?? false
        crop = try container.decodeIfPresent(Rect2.self, forKey: .crop) ?? fallback.crop
        captionScale = try container.decodeIfPresent(Double.self, forKey: .captionScale) ?? fallback.captionScale
        captionAtTop = try container.decodeIfPresent(Bool.self, forKey: .captionAtTop) ?? fallback.captionAtTop
        captionColor = try container.decodeIfPresent(RGBAColor.self, forKey: .captionColor) ?? fallback.captionColor
        deviceFrame = try container.decodeIfPresent(Bool.self, forKey: .deviceFrame) ?? fallback.deviceFrame
        cameraStage = try container.decodeIfPresent(CameraStage.self, forKey: .cameraStage) ?? fallback.cameraStage
        musicFile = try container.decodeIfPresent(String.self, forKey: .musicFile)
        microphoneVolume = try container.decodeIfPresent(Double.self, forKey: .microphoneVolume) ?? fallback.microphoneVolume
        videoVolume = try container.decodeIfPresent(Double.self, forKey: .videoVolume) ?? fallback.videoVolume
        musicVolume = try container.decodeIfPresent(Double.self, forKey: .musicVolume) ?? fallback.musicVolume
        cleanVoice = try container.decodeIfPresent(Bool.self, forKey: .cleanVoice) ?? fallback.cleanVoice
        clickSounds = try container.decodeIfPresent(Bool.self, forKey: .clickSounds) ?? fallback.clickSounds
        shadowSoftness = try container.decodeIfPresent(Double.self, forKey: .shadowSoftness) ?? fallback.shadowSoftness
        shadowAngle = try container.decodeIfPresent(Double.self, forKey: .shadowAngle) ?? fallback.shadowAngle
        shadowDistance = try container.decodeIfPresent(Double.self, forKey: .shadowDistance) ?? fallback.shadowDistance
        backgroundBlur = try container.decodeIfPresent(Double.self, forKey: .backgroundBlur) ?? fallback.backgroundBlur
        flags = try container.decodeIfPresent([Double].self, forKey: .flags) ?? fallback.flags
        smoothClips = try container.decodeIfPresent([UUID: Bool].self, forKey: .smoothClips) ?? fallback.smoothClips
        shortcutScale = try container.decodeIfPresent(Double.self, forKey: .shortcutScale) ?? fallback.shortcutScale
        hiddenShortcuts = try container.decodeIfPresent([String].self, forKey: .hiddenShortcuts) ?? fallback.hiddenShortcuts
        instantZoom = try container.decodeIfPresent(Bool.self, forKey: .instantZoom) ?? fallback.instantZoom
        focusGlass = try container.decodeIfPresent(Bool.self, forKey: .focusGlass) ?? fallback.focusGlass
        cameraDelay = try container.decodeIfPresent(Double.self, forKey: .cameraDelay) ?? fallback.cameraDelay
        cameraCutout = try container.decodeIfPresent(Bool.self, forKey: .cameraCutout) ?? fallback.cameraCutout
        cameraLook = try container.decodeIfPresent(CameraLook.self, forKey: .cameraLook) ?? fallback.cameraLook
        cameraLookStrength = try container.decodeIfPresent(Double.self, forKey: .cameraLookStrength) ?? fallback.cameraLookStrength
        cameraSharpen = try container.decodeIfPresent(Double.self, forKey: .cameraSharpen) ?? fallback.cameraSharpen
        fadeCursorWhileTyping = try container.decodeIfPresent(Bool.self, forKey: .fadeCursorWhileTyping) ?? fallback.fadeCursorWhileTyping
        cursorTilt = try container.decodeIfPresent(Bool.self, forKey: .cursorTilt) ?? fallback.cursorTilt
        socialGuide = try container.decodeIfPresent(Bool.self, forKey: .socialGuide) ?? fallback.socialGuide
        annotations = try container.decodeIfPresent([FilmAnnotation].self, forKey: .annotations) ?? fallback.annotations
        playhead = try container.decodeIfPresent(Double.self, forKey: .playhead) ?? fallback.playhead
        hideDesktopIcons = try container.decodeIfPresent(Bool.self, forKey: .hideDesktopIcons) ?? fallback.hideDesktopIcons
        excludeNotifications = try container.decodeIfPresent(Bool.self, forKey: .excludeNotifications) ?? fallback.excludeNotifications
        loupeSize = try container.decodeIfPresent(Double.self, forKey: .loupeSize) ?? fallback.loupeSize
        loupeStrength = try container.decodeIfPresent(Double.self, forKey: .loupeStrength) ?? fallback.loupeStrength
        clickScale = try container.decodeIfPresent(Double.self, forKey: .clickScale) ?? fallback.clickScale
        clickTint = try container.decodeIfPresent(RGBAColor.self, forKey: .clickTint) ?? fallback.clickTint
        shortcutAtTop = try container.decodeIfPresent(Bool.self, forKey: .shortcutAtTop) ?? fallback.shortcutAtTop
        shortcutKeycaps = try container.decodeIfPresent(Bool.self, forKey: .shortcutKeycaps) ?? fallback.shortcutKeycaps
        splitAxis = try container.decodeIfPresent(SplitAxis.self, forKey: .splitAxis) ?? fallback.splitAxis
        hideSensitive = try container.decodeIfPresent(Bool.self, forKey: .hideSensitive) ?? fallback.hideSensitive
        faceBlurTakes = try container.decodeIfPresent([UUID].self, forKey: .faceBlurTakes) ?? fallback.faceBlurTakes
        transparentBackdrop = try container.decodeIfPresent(Bool.self, forKey: .transparentBackdrop) ?? fallback.transparentBackdrop
        cursorFill = try container.decodeIfPresent(RGBAColor.self, forKey: .cursorFill) ?? fallback.cursorFill
        cursorOutline = try container.decodeIfPresent(RGBAColor.self, forKey: .cursorOutline) ?? fallback.cursorOutline
        cursorPaint = try container.decodeIfPresent(CursorFill.self, forKey: .cursorPaint) ?? fallback.cursorPaint
        cursorShadow = try container.decodeIfPresent(Bool.self, forKey: .cursorShadow) ?? fallback.cursorShadow
        cursorShadowStrength = try container.decodeIfPresent(Double.self, forKey: .cursorShadowStrength) ?? fallback.cursorShadowStrength
        cursorPress = try container.decodeIfPresent(Bool.self, forKey: .cursorPress) ?? fallback.cursorPress
        trailLength = try container.decodeIfPresent(Int.self, forKey: .trailLength) ?? fallback.trailLength
        cursorSpotlight = try container.decodeIfPresent(Bool.self, forKey: .cursorSpotlight) ?? fallback.cursorSpotlight
        spotlightRadius = try container.decodeIfPresent(Double.self, forKey: .spotlightRadius) ?? fallback.spotlightRadius
        autoCursorKind = try container.decodeIfPresent(Bool.self, forKey: .autoCursorKind) ?? fallback.autoCursorKind
    }
}

public struct LookPreset: Equatable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var name: String
    public var style: StageStyle
    public var cursorStyle: CursorStyle
    public var finish: FilmFinish
    public var export: ExportSpec

    public init(
        id: UUID = UUID(),
        name: String,
        style: StageStyle,
        cursorStyle: CursorStyle,
        finish: FilmFinish,
        export: ExportSpec
    ) {
        self.id = id
        self.name = name
        self.style = style
        self.cursorStyle = cursorStyle
        self.finish = finish
        self.export = export
    }
}

public enum LoupeMath {
    public static func clampedSize(_ value: Double) -> Double {
        MathSupport.clamp(value, 0.12, 0.55)
    }

    public static func clampedStrength(_ value: Double) -> Double {
        max(value, 1.2)
    }
}

public enum CursorLoop {
    /// Pulls the pointer back toward its starting point during the last stretch of the film.
    public static func position(
        current: Vec2,
        start: Vec2,
        outputTime: Double,
        duration: Double,
        window: Double = 0.7
    ) -> Vec2 {
        guard duration > window, outputTime >= duration - window else { return current }
        let amount = MathSupport.easeInOut((outputTime - (duration - window)) / window)
        return Vec2.lerp(current, start, amount)
    }
}

public enum CropMath {
    public static func clamped(_ crop: Rect2) -> Rect2 {
        let width = MathSupport.clamp(crop.width, 0.05, 1)
        let height = MathSupport.clamp(crop.height, 0.05, 1)
        let x = MathSupport.clamp(crop.x, 0, 1 - width)
        let y = MathSupport.clamp(crop.y, 0, 1 - height)
        return Rect2(x: x, y: y, width: width, height: height)
    }

    /// Moving an edge on the initial full-frame crop must change the
    /// picture. Keep a flush far edge anchored as the handle moves back.
    public static func adjusting(_ crop: Rect2, _ field: WritableKeyPath<Rect2, Double>, to value: Double) -> Rect2 {
        var next = clamped(crop)
        if field == \.x {
            let x = MathSupport.clamp(value, 0, 0.95)
            next.width = next.maxX >= 1 - 0.000_001 ? 1 - x : min(next.width, 1 - x)
            next.x = x
        } else if field == \.y {
            let y = MathSupport.clamp(value, 0, 0.95)
            next.height = next.maxY >= 1 - 0.000_001 ? 1 - y : min(next.height, 1 - y)
            next.y = y
        } else {
            next[keyPath: field] = value
        }
        return clamped(next)
    }

    public static func remap(_ point: Vec2, crop: Rect2) -> Vec2 {
        let crop = clamped(crop)
        let width = max(crop.width, 0.001)
        let height = max(crop.height, 0.001)
        return Vec2(
            x: MathSupport.clamp((point.x - crop.x) / width, 0, 1),
            y: MathSupport.clamp((point.y - crop.y) / height, 0, 1)
        )
    }

    public static func remap(_ track: CursorTrack, crop: Rect2) -> CursorTrack {
        let crop = clamped(crop)
        guard crop != .unit else { return track }
        return CursorTrack(
            samples: track.samples.map {
                CursorSample(time: $0.time, position: remap($0.position, crop: crop), leftDown: $0.leftDown, rightDown: $0.rightDown, kind: $0.kind, outsideCapture: $0.outsideCapture)
            },
            clicks: track.clicks.map {
                ClickEvent(id: $0.id, time: $0.time, position: remap($0.position, crop: crop), button: $0.button, isDown: $0.isDown)
            },
            keys: track.keys
        )
    }
}

public enum AutoAspect {
    public static func nearest(width: Int, height: Int) -> AspectPreset {
        let ratio = Double(max(width, 1)) / Double(max(height, 1))
        return AspectPreset.allCases.min { abs($0.ratio - ratio) < abs($1.ratio - ratio) } ?? .wide
    }
}

public enum HexColor {
    public static func parse(_ text: String) -> RGBAColor? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let number = Int(value, radix: 16) else { return nil }
        return RGBAColor(
            r: Double((number >> 16) & 0xFF) / 255,
            g: Double((number >> 8) & 0xFF) / 255,
            b: Double(number & 0xFF) / 255
        )
    }

    public static func string(_ color: RGBAColor) -> String {
        let r = Int((MathSupport.clamp(color.r, 0, 1) * 255).rounded())
        let g = Int((MathSupport.clamp(color.g, 0, 1) * 255).rounded())
        let b = Int((MathSupport.clamp(color.b, 0, 1) * 255).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

public enum TranscriptCleanup {
    private static let fillers: Set<String> = ["um", "uh", "erm", "ah", "hmm", "mm"]

    public static func isFiller(_ text: String) -> Bool {
        let words = text.lowercased()
            .split { !$0.isLetter }
            .map(String.init)
        guard !words.isEmpty else { return false }
        return words.allSatisfy { fillers.contains($0) }
    }

    public static func fillerIDs(in cues: [CaptionCue]) -> Set<UUID> {
        Set(cues.filter { isFiller($0.text) }.map(\.id))
    }

    /// Gaps between caption lines that are long enough to shorten.
    public static func longPauses(in cues: [CaptionCue], minimum: Double = 1.1) -> [(takeID: UUID, start: Double, end: Double)] {
        let grouped = Dictionary(grouping: cues, by: \.takeID)
        var pauses: [(takeID: UUID, start: Double, end: Double)] = []
        for (takeID, lines) in grouped {
            let ordered = lines.sorted { $0.sourceStart < $1.sourceStart }
            for index in 1..<ordered.count {
                let gapStart = ordered[index - 1].sourceEnd
                let gapEnd = ordered[index].sourceStart
                if gapEnd - gapStart >= minimum {
                    pauses.append((takeID, gapStart + 0.12, gapEnd - 0.12))
                }
            }
        }
        return pauses.filter { $0.end - $0.start > 0.2 }
    }
}
