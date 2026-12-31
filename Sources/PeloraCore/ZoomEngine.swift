import Foundation

public enum ZoomFocus: String, Codable, CaseIterable, Sendable {
    case endpoints
    case followCursor
    case pinned
}

public struct ZoomSegment: Equatable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var takeID: UUID
    /// Source time on the take, so cuts do not detach the zoom from the action.
    public var sourceStart: Double
    public var sourceEnd: Double
    public var scale: Double
    public var focus: ZoomFocus
    public var pinnedPoint: Vec2
    public var enabled: Bool
    public var generated: Bool

    public init(
        id: UUID = UUID(),
        takeID: UUID,
        sourceStart: Double,
        sourceEnd: Double,
        scale: Double = 1.85,
        focus: ZoomFocus = .followCursor,
        pinnedPoint: Vec2 = Vec2(x: 0.5, y: 0.5),
        enabled: Bool = true,
        generated: Bool = true
    ) {
        self.id = id
        self.takeID = takeID
        self.sourceStart = sourceStart
        self.sourceEnd = sourceEnd
        self.scale = scale
        self.focus = focus
        self.pinnedPoint = pinnedPoint
        self.enabled = enabled
        self.generated = generated
    }

    public var duration: Double { max(0, sourceEnd - sourceStart) }

    public func contains(_ time: Double) -> Bool {
        enabled && time >= sourceStart && time <= sourceEnd
    }
}

public struct ZoomSettings: Equatable, Sendable, Codable {
    public var enabled: Bool
    public var scale: Double
    public var leadIn: Double
    public var leadOut: Double
    public var groupGap: Double
    public var proximity: Double
    public var ease: Double
    public var instant: Bool
    public var focus: ZoomFocus

    public init(
        enabled: Bool = true,
        scale: Double = 1.85,
        leadIn: Double = 0.75,
        leadOut: Double = 1.65,
        groupGap: Double = 2.4,
        proximity: Double = 0.22,
        ease: Double = 0.62,
        instant: Bool = false,
        focus: ZoomFocus = .endpoints
    ) {
        self.enabled = enabled
        self.scale = scale
        self.leadIn = leadIn
        self.leadOut = leadOut
        self.groupGap = groupGap
        self.proximity = proximity
        self.ease = ease
        self.instant = instant
        self.focus = focus
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        scale = try container.decodeIfPresent(Double.self, forKey: .scale) ?? 1.85
        leadIn = try container.decodeIfPresent(Double.self, forKey: .leadIn) ?? 0.75
        leadOut = try container.decodeIfPresent(Double.self, forKey: .leadOut) ?? 1.45
        groupGap = try container.decodeIfPresent(Double.self, forKey: .groupGap) ?? 2.4
        proximity = try container.decodeIfPresent(Double.self, forKey: .proximity) ?? 0.22
        ease = try container.decodeIfPresent(Double.self, forKey: .ease) ?? 0.42
        // Existing films keep the tracking choice used by their generated segments.
        focus = try container.decodeIfPresent(ZoomFocus.self, forKey: .focus) ?? .followCursor
        instant = try container.decodeIfPresent(Bool.self, forKey: .instant) ?? false
    }
}

public struct CameraPose: Equatable, Sendable {
    public var center: Vec2
    public var scale: Double

    public init(center: Vec2, scale: Double) {
        self.center = center
        self.scale = scale
    }

    public static let identity = CameraPose(center: Vec2(x: 0.5, y: 0.5), scale: 1)
}

public enum ZoomEngine {
    public static func generate(takeID: UUID, track: CursorTrack, settings: ZoomSettings, duration: Double? = nil) -> [ZoomSegment] {
        guard settings.enabled else { return [] }

        var marks: [(time: Double, point: Vec2)] = track.clicks
            .filter(\.isDown)
            .map { ($0.time, $0.position) }

        // Continue holding the shot through typing, even during a long burst.
        for key in track.keys where key.isTyping {
            let pointer = track.sample(at: key.time)
            if pointer.outsideCapture != true { marks.append((key.time, pointer.position)) }
        }
        marks.sort { $0.time < $1.time }
        guard !marks.isEmpty else { return [] }

        var groups: [[(time: Double, point: Vec2)]] = []
        var current: [(time: Double, point: Vec2)] = [marks[0]]
        for mark in marks.dropFirst() {
            let last = current[current.count - 1]
            let closeInTime = mark.time - last.time <= settings.groupGap
            let closeInSpace = mark.point.distance(to: last.point) <= settings.proximity
            if closeInTime && closeInSpace {
                current.append(mark)
            } else {
                groups.append(current)
                current = [mark]
            }
        }
        groups.append(current)

        let segments: [ZoomSegment] = groups.map { group in
            let start = max(0, group[0].time - settings.leadIn)
            let end = min(group[group.count - 1].time + settings.leadOut, duration ?? .infinity)
            let focus = group[0].point
            return ZoomSegment(
                takeID: takeID,
                sourceStart: start,
                sourceEnd: end,
                scale: settings.scale,
                focus: settings.focus,
                pinnedPoint: focus,
                generated: true
            )
        }

        // A brief change of target is a pan. Only pull back when there is
        // enough time to show the whole screen before the next action.
        return merge(segments.filter { $0.duration > 0.05 }, gap: 0.32)
    }

    public static func pose(
        at sourceTime: Double,
        track: CursorTrack,
        segments: [ZoomSegment],
        settings: ZoomSettings
    ) -> CameraPose {
        var result = CameraPose.identity
        // Composite overlapping edits by their eased weight, not by switching
        // the winning segment abruptly on its first frame.
        func composite(_ segment: ZoomSegment) {
            let peak = max(1, segment.scale)
            guard peak > 1 else { return }
            let ramp = min(max(settings.ease, 0.10), segment.duration * 0.45)
            let edge = min(sourceTime - segment.sourceStart, segment.sourceEnd - sourceTime)
            let weight = settings.instant ? 1 : smooth(edge / max(ramp, 0.001))
            guard weight > 0 else { return }
            let target: Vec2
            switch segment.focus {
            case .pinned:
                target = segment.pinnedPoint
            case .endpoints:
                target = endpointCenter(track: track, segment: segment, at: sourceTime, scale: peak)
            case .followCursor:
                target = followedCenter(track: track, segment: segment, at: sourceTime, scale: peak)
            }
            // Interpolate the viewport, so scale and translation start and
            // finish together instead of hitting the image boundary mid-ramp.
            let destination = clampCenter(target, scale: peak)
            let strength = weight * (1 - 1 / peak)
            let center = Vec2.lerp(Vec2(x: 0.5, y: 0.5), destination, weight)
            if result.scale == 1 {
                result = CameraPose(center: center, scale: 1 / (1 - strength))
            } else {
                result.center = Vec2.lerp(result.center, destination, weight)
                result.scale = MathSupport.lerp(result.scale, peak, weight)
                result.center = clampCenter(result.center, scale: result.scale)
            }
        }
        // Regenerating automatic zooms appends them after manual edits.
        // Manual framing must still have priority regardless of array order.
        if settings.enabled {
            for segment in segments where segment.generated && segment.contains(sourceTime) { composite(segment) }
        }
        for segment in segments where !segment.generated && segment.contains(sourceTime) { composite(segment) }
        return result
    }

    /// Visible source rectangle for a pose, in normalized capture space.
    public static func visibleRect(for pose: CameraPose) -> Rect2 {
        let scale = max(pose.scale, 1)
        let width = 1 / scale
        let height = 1 / scale
        let center = clampCenter(pose.center, scale: scale)
        return Rect2(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
    }

    /// Quintic ease with zero velocity and acceleration at both ends.
    private static func smooth(_ t: Double) -> Double {
        let x = MathSupport.clamp(t, 0, 1)
        return x * x * x * (10 + x * (6 * x - 15))
    }

    /// Capture the two actions once in source time. Movement between them cannot bend
    /// the path, and a single click stays framed even if the mouse moves away.
    private static func endpointCenter(
        track: CursorTrack, segment: ZoomSegment, at time: Double, scale: Double
    ) -> Vec2 {
        let start = segment.sourceStart, end = segment.sourceEnd
        let first = track.clicks.first { $0.isDown && $0.time >= start && $0.time <= end }
        let last = track.clicks.last { $0.isDown && $0.time <= end && $0.time >= start }
        func point(at t: Double) -> Vec2 {
            let sample = track.sample(at: t)
            return track.hasPointerTrack && sample.outsideCapture != true ? sample.position : segment.pinnedPoint
        }
        let a = clampCenter(first?.position ?? point(at: start), scale: scale)
        let b = clampCenter(last?.position ?? point(at: end), scale: scale)
        guard a.distance(to: b) > 0.14 / scale else { return a }

        // Reserve a short hold at each end of a manual pan. Closely spaced clicks
        // still get a gradual transition, even if they are just a few frames apart.
        let margin = segment.duration * 0.22
        let from = first?.time ?? start + margin
        let to = last?.time ?? end - margin
        let duration = min(segment.duration, max(0.55, to - from))
        let begin = MathSupport.clamp((from + to - duration) * 0.5, start, end - duration)
        return Vec2.lerp(a, b, smooth((time - begin) / duration))
    }

    /// Sample on a fixed source-time grid, independent of playback rate and seek order.
    /// The safe area travels with the camera. Returning a few pixels after a large
    /// movement therefore leaves it completely still, including at the screen edges.
    private static func followedCenter(
        track: CursorTrack, segment: ZoomSegment, at time: Double, scale: Double
    ) -> Vec2 {
        guard track.hasPointerTrack else { return segment.pinnedPoint }
        let click = track.clicks.first {
            $0.isDown && $0.time >= segment.sourceStart && $0.time <= segment.sourceEnd
        }
        let start = min(click?.time ?? segment.sourceStart, segment.sourceStart + 0.8)
        var center = clampCenter(click?.position ?? segment.pinnedPoint, scale: scale)
        let safe = 0.145 / scale
        let interval = 1.0 / 12
        let lead = 0.38
        let window = 0.72
        let limit = min(segment.sourceEnd, time + lead, track.duration + interval)
        guard limit >= start else { return center }
        var result = center
        var index = 0
        while true {
            let t = start + Double(index) * interval
            guard t <= limit else { break }
            index += 1
            let sample = track.sample(at: t)
            guard sample.outsideCapture != true else { continue }
            let p = sample.position
            let next = clampCenter(Vec2(
                x: MathSupport.clamp(center.x, p.x - safe, p.x + safe),
                y: MathSupport.clamp(center.y, p.y - safe, p.y + safe)
            ), scale: scale)
            // Overlap eased movements. Older steps collapse into one settled centre.
            let age = time + lead - t
            result = age >= window ? next : result + (next - center) * smooth(age / window)
            center = next
        }
        return result
    }

    private static func clampCenter(_ center: Vec2, scale: Double) -> Vec2 {
        let half = 0.5 / max(scale, 1)
        return Vec2(
            x: MathSupport.clamp(center.x, half, 1 - half),
            y: MathSupport.clamp(center.y, half, 1 - half)
        )
    }

    private static func merge(_ segments: [ZoomSegment], gap: Double) -> [ZoomSegment] {
        guard var current = segments.first else { return [] }
        var result: [ZoomSegment] = []
        for next in segments.dropFirst() {
            if next.sourceStart - current.sourceEnd <= gap {
                current.sourceEnd = max(current.sourceEnd, next.sourceEnd)
            } else {
                result.append(current)
                current = next
            }
        }
        result.append(current)
        return result
    }
}
