import Foundation

public enum ZoomFocus: String, Codable, Sendable {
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

    public init(
        enabled: Bool = true,
        scale: Double = 1.85,
        leadIn: Double = 0.75,
        leadOut: Double = 1.65,
        groupGap: Double = 2.4,
        proximity: Double = 0.22,
        ease: Double = 0.62,
        instant: Bool = false
    ) {
        self.enabled = enabled
        self.scale = scale
        self.leadIn = leadIn
        self.leadOut = leadOut
        self.groupGap = groupGap
        self.proximity = proximity
        self.ease = ease
        self.instant = instant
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
                focus: .followCursor,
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
        for segment in segments where segment.contains(sourceTime) && (settings.enabled || !segment.generated) {
            let peak = max(1, segment.scale)
            guard peak > 1 else { continue }
            let ramp = min(max(settings.ease, 0.10), segment.duration * 0.45)
            let edge = min(sourceTime - segment.sourceStart, segment.sourceEnd - sourceTime)
            let weight = settings.instant ? 1 : smooth(edge / max(ramp, 0.001))
            guard weight > 0 else { continue }
            let target = segment.focus == .pinned
                ? segment.pinnedPoint
                : followedCenter(track: track, segment: segment, at: sourceTime, scale: peak)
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

    private static func followedCenter(
        track: CursorTrack, segment: ZoomSegment, at time: Double, scale: Double
    ) -> Vec2 {
        guard track.hasPointerTrack else { return segment.pinnedPoint }
        // Frame the actual click before it happens. Small movements inside the
        // safe area never move the camera. Look ahead when the cursor travels.
        let firstClick = track.clicks.first {
            $0.isDown && $0.time >= segment.sourceStart && $0.time <= segment.sourceEnd
        }
        let anchor = firstClick?.position ?? segment.pinnedPoint
        let start = min(firstClick?.time ?? segment.sourceStart, segment.sourceStart + 0.8)
        let safe = 0.17 / scale
        func offset(_ displacement: Double) -> Double {
            let outside = max(0, abs(displacement) - safe)
            return (displacement < 0 ? -1 : 1) * outside * smooth(outside / 0.10)
        }
        var target = Vec2.zero
        var total = 0.0
        // Fixed work per frame, even when scrubbing a multi-minute recording.
        for i in -12...12 {
            let delta = Double(i) / 12
            let t = min(segment.sourceEnd, max(start, time + 0.075 + delta * 0.29))
            let sample = track.sample(at: t)
            let point = sample.outsideCapture == true ? anchor : sample.position
            let w = (1 - delta * delta) * (1 - delta * delta)
            let shift = Vec2(x: offset(point.x - anchor.x), y: offset(point.y - anchor.y))
            target = target + clampCenter(anchor + shift, scale: scale) * w
            total += w
        }
        return Vec2.lerp(clampCenter(anchor, scale: scale), target * (1 / total), smooth((time - start) / 0.30))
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
