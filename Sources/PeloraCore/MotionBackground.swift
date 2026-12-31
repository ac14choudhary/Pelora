import Foundation

public enum MotionFamily: String, CaseIterable, Sendable {
    case dither = "Dither"
    case ascii = "ASCII"
    case meadow = "Meadow"
    case aura = "Aura"
    case lines = "Lines"
    case orbit = "Orbit"

    public var presets: [MotionPreset] {
        MotionPreset.allCases.filter { $0.family == self }
    }
}

public enum MotionPreset: String, Codable, Sendable, CaseIterable {
    case drift, current, eddy, lagoon, saffron, cobalt
    case diffusion, ribbons, symbols, cascade, halo, signal
    case daisies, poppies, night, lilac, honey, frost
    case dawn, aurora, silk
    case contours, prism, tides
    case stardust, bokeh, eclipse

    public var family: MotionFamily {
        switch self {
        case .drift, .current, .eddy, .lagoon, .saffron, .cobalt: .dither
        case .diffusion, .ribbons, .symbols, .cascade, .halo, .signal: .ascii
        case .daisies, .poppies, .night, .lilac, .honey, .frost: .meadow
        case .dawn, .aurora, .silk: .aura
        case .contours, .prism, .tides: .lines
        case .stardust, .bokeh, .eclipse: .orbit
        }
    }
}

public struct MotionBackground: Equatable, Codable, Sendable {
    public var preset: MotionPreset
    public var speed: Double

    public init(preset: MotionPreset = .drift, speed: Double = 1) {
        self.preset = preset
        self.speed = speed
    }

    /// Film time keeps the pattern continuous across trims, speed changes and clip boundaries.
    public func phase(at outputTime: Double) -> Double {
        max(0, outputTime) * min(2, max(0, speed))
    }
}
