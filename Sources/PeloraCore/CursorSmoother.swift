import Foundation

public struct CursorStyle: Equatable, Sendable, Codable {
    /// 0 keeps the recorded path. 1 is the smoothest glide.
    public var smoothing: Double
    public var size: Double
    public var hideWhenIdle: Bool
    public var idleDelay: Double
    public var clickHighlight: Bool
    public var motionBlur: Bool
    public var hidden: Bool

    public init(
        smoothing: Double = 0.62,
        size: Double = 1.35,
        hideWhenIdle: Bool = true,
        idleDelay: Double = 1.4,
        clickHighlight: Bool = true,
        motionBlur: Bool = true,
        hidden: Bool = false
    ) {
        self.smoothing = smoothing
        self.size = size
        self.hideWhenIdle = hideWhenIdle
        self.idleDelay = idleDelay
        self.clickHighlight = clickHighlight
        self.motionBlur = motionBlur
        self.hidden = hidden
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
    /// Builds a deterministic cursor path. Clicks pull the rendered pointer back
    /// onto the recorded point so a smoothed cursor still lands on the control.
    public static func render(
        track: CursorTrack,
        style: CursorStyle,
        at time: Double
    ) -> RenderedCursor {
        if style.hidden || track.samples.isEmpty {
            let raw = track.sample(at: time)
            return RenderedCursor(position: raw.position, opacity: 0, velocity: .zero, clickPulse: 0)
        }

        let step = 1.0 / 120.0
        let start = max(0, time - 0.45)
        var position = track.sample(at: start).position
        var velocity = Vec2.zero
        var t = start
        let smoothing = MathSupport.clamp(style.smoothing, 0, 1)

        while t < time {
            let dt = min(step, time - t)
            t += dt
            let raw = track.sample(at: t)
            let stiffness = raw.isDragging ? 46.0 : MathSupport.lerp(34.0, 9.0, smoothing)
            let damping = 2 * MathSupport.sqrt(stiffness)
            let delta = raw.position - position
            let accel = delta * stiffness - velocity * damping
            velocity = velocity + accel * dt
            position = position + velocity * dt

            if let click = nearestClick(track, around: t, window: 0.05) {
                let pull = 1 - MathSupport.clamp(abs(click.time - t) / 0.05, 0, 1)
                position = Vec2.lerp(position, click.position, pull * 0.85)
            }
        }

        let opacity = idleOpacity(track: track, style: style, at: time)
        let pulse = clickPulse(track: track, at: time)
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

    private static func nearestClick(_ track: CursorTrack, around time: Double, window: Double) -> ClickEvent? {
        track.clicks
            .filter { $0.isDown && abs($0.time - time) <= window }
            .min { abs($0.time - time) < abs($1.time - time) }
    }

    private static func clickPulse(track: CursorTrack, at time: Double) -> Double {
        guard let click = track.clicks.last(where: { $0.isDown && $0.time <= time }) else { return 0 }
        let age = time - click.time
        if age > 0.38 { return 0 }
        return 1 - age / 0.38
    }
}
