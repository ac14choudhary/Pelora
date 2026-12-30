import Foundation

public enum MotionFamily: String, CaseIterable, Sendable {
    case dither = "Dither"
    case ascii = "ASCII"
    case meadow = "Meadow"

    public var presets: [MotionPreset] {
        switch self {
        case .dither: [.drift, .current, .eddy]
        case .ascii: [.diffusion, .ribbons, .symbols]
        case .meadow: [.daisies, .poppies, .night]
        }
    }
}

public enum MotionPreset: String, Codable, Sendable, CaseIterable {
    case drift, current, eddy
    case diffusion, ribbons, symbols
    case daisies, poppies, night

    public var family: MotionFamily {
        switch self {
        case .drift, .current, .eddy: .dither
        case .diffusion, .ribbons, .symbols: .ascii
        case .daisies, .poppies, .night: .meadow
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
