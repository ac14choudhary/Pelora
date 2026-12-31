import Foundation

public struct CursorStyle: Equatable, Sendable, Codable {
    /// 0 keeps the recorded path. 1 is the smoothest glide.
    public var smoothing: Double
    public static let defaultSize = 1.35
    public static let sizeRange = 0.5...4.0
    public var size: Double
    public var hideWhenIdle: Bool
    public var idleDelay: Double
    public var clickHighlight: Bool
    public var motionBlur: Bool
    public var hidden: Bool
    public var clickDuration: Double

    public init(
        smoothing: Double = 0.62,
        size: Double = CursorStyle.defaultSize,
        hideWhenIdle: Bool = true,
        idleDelay: Double = 1.4,
        clickHighlight: Bool = true,
        motionBlur: Bool = false,
        hidden: Bool = false,
        clickDuration: Double = 0.38
    ) {
        self.smoothing = smoothing
        self.size = size
        self.hideWhenIdle = hideWhenIdle
        self.idleDelay = idleDelay
        self.clickHighlight = clickHighlight
        self.motionBlur = motionBlur
        self.hidden = hidden
        self.clickDuration = clickDuration
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        smoothing = try container.decodeIfPresent(Double.self, forKey: .smoothing) ?? 0.62
        size = try container.decodeIfPresent(Double.self, forKey: .size) ?? Self.defaultSize
        hideWhenIdle = try container.decodeIfPresent(Bool.self, forKey: .hideWhenIdle) ?? true
        idleDelay = try container.decodeIfPresent(Double.self, forKey: .idleDelay) ?? 1.4
        clickHighlight = try container.decodeIfPresent(Bool.self, forKey: .clickHighlight) ?? true
        motionBlur = try container.decodeIfPresent(Bool.self, forKey: .motionBlur) ?? true
        hidden = try container.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
        clickDuration = try container.decodeIfPresent(Double.self, forKey: .clickDuration) ?? 0.38
    }
}

public struct RenderedCursor: Equatable, Sendable {
    public var position: Vec2
    public var opacity: Double
    public var velocity: Vec2
    public var clickPulse: Double

    public init(position: Vec2, opacity: Double, velocity: Vec2, clickPulse: Double) {
        self.position = position
        self.opacity = opacity
        self.velocity = velocity
        self.clickPulse = clickPulse
    }
}

public enum CursorSmoother {
    /// Translate the last half second of output into this clip's source clock.
    /// A short final clip holds its own first sample, never a previous take's.
    public static func freezeTime(for clip: Clip) -> Double {
        max(clip.sourceStart, clip.sourceEnd - 0.5 * max(clip.speed, 0.05))
    }

    /// Builds a deterministic cursor path. Clicks pull the rendered pointer back
    /// onto the recorded point so a smoothed cursor still lands on the control.
    public static func render(
        track: CursorTrack,
        style: CursorStyle,
        at sourceTime: Double,
        freezeAfter: Double? = nil
    ) -> RenderedCursor {
        let time = min(sourceTime, freezeAfter ?? .infinity)
        if style.hidden || track.samples.isEmpty {
            let raw = track.sample(at: time)
            return RenderedCursor(position: raw.position, opacity: 0, velocity: .zero, clickPulse: 0)
        }

        let raw = track.sample(at: time)
        guard raw.outsideCapture != true else {
            return RenderedCursor(position: raw.position, opacity: 0, velocity: .zero, clickPulse: 0)
        }
        // We have the whole recording. A short, symmetric filter removes jitter
        // without making a moving cursor trail the actual interaction.
        let smoothing = MathSupport.clamp(style.smoothing, 0, 1)
        var position = raw.position
        if smoothing > 0, !raw.isDragging {
            let radius = 0.10 * smoothing
            var sum = raw.position * 6
            var weight = 6.0
            for i in 1...5 {
                let delta = radius * Double(i) / 5
                let w = Double(6 - i)
                for offset in [-delta, delta] {
                    let sample = track.sample(at: min(time + offset, freezeAfter ?? .infinity))
                    if sample.outsideCapture != true {
                        sum = sum + sample.position * w
                        weight += w
                    }
                }
            }
            position = sum * (1 / weight)
            if let click = nearestClick(track, around: time, window: 0.045, before: freezeAfter ?? .infinity) {
                let strength = 1 - abs(click.time - time) / 0.045
                position = Vec2.lerp(position, click.position, strength)
            }
        }
        let past = track.sample(at: time - 1.0 / 60.0)
        let future = track.sample(at: min(time + 1.0 / 60.0, freezeAfter ?? .infinity))
        let velocity = sourceTime >= (freezeAfter ?? .infinity) ? Vec2.zero : (future.position - past.position) * 30
        let opacity = idleOpacity(track: track, style: style, at: time)
        // A genuine click just before the hold still finishes its animation.
        let pulse = clickPulse(track: track, at: sourceTime, latestClick: time, duration: style.clickDuration)
        return RenderedCursor(position: position, opacity: opacity, velocity: velocity, clickPulse: pulse)
    }

    public static func idleOpacity(track: CursorTrack, style: CursorStyle, at time: Double) -> Double {
        guard style.hideWhenIdle else { return 1 }
        let lookback = style.idleDelay + 0.35
        let earlier = track.sample(at: max(0, time - lookback)).position
        let now = track.sample(at: time).position
        if earlier.distance(to: now) > 0.004 { return 1 }

        var idleFor = 0.0
        var probe = time
        while probe > 0 && idleFor < lookback {
            let a = track.sample(at: probe).position
            let b = track.sample(at: max(0, probe - 0.05)).position
            if a.distance(to: b) > 0.0015 { break }
            idleFor += 0.05
            probe -= 0.05
        }
        if idleFor <= style.idleDelay { return 1 }
        let fade = (idleFor - style.idleDelay) / 0.28
        return MathSupport.clamp(1 - fade, 0, 1)
    }

    private static func nearestClick(_ track: CursorTrack, around time: Double, window: Double, before limit: Double) -> ClickEvent? {
        track.clicks
            .filter { $0.isDown && $0.time <= limit && abs($0.time - time) <= window }
            .min { abs($0.time - time) < abs($1.time - time) }
    }

    private static func clickPulse(track: CursorTrack, at time: Double, latestClick: Double, duration: Double) -> Double {
        guard let click = track.clicks.last(where: { $0.isDown && $0.time <= latestClick }) else { return 0 }
        let age = time - click.time
        let span = max(duration, 0.12)
        if age > span { return 0 }
        let t = age / span
        // Ease out so the mark leaves quickly and then settles.
        return 1 - (t * t * (3 - 2 * t))
    }
}
