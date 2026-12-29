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
        leadOut: Double = 1.45,
        groupGap: Double = 2.4,
        proximity: Double = 0.22,
        ease: Double = 0.42,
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
    public static func generate(takeID: UUID, track: CursorTrack, settings: ZoomSettings) -> [ZoomSegment] {
        guard settings.enabled else { return [] }

        var marks: [(time: Double, point: Vec2)] = track.clicks
            .filter(\.isDown)
            .map { ($0.time, $0.position) }

        let typing = track.keys.filter(\.isTyping).map(\.time)
        if let first = typing.first {
            var burstStart = first
            var previous = first
            for time in typing.dropFirst() {
                if time - previous > 0.7 {
                    let point = track.sample(at: burstStart).position
                    marks.append((burstStart, point))
                    burstStart = time
                }
                previous = time
            }
            marks.append((burstStart, track.sample(at: burstStart).position))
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

        var segments: [ZoomSegment] = groups.map { group in
            let start = max(0, group[0].time - settings.leadIn)
            let end = group[group.count - 1].time + settings.leadOut
            let focus = average(group.map(\.point))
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

        segments = merge(segments, gap: 0.4)
        return segments
    }

    public static func pose(
        at sourceTime: Double,
        track: CursorTrack,
        segments: [ZoomSegment],
        settings: ZoomSettings
    ) -> CameraPose {
        let active = segments.filter { $0.contains(sourceTime) }
        guard let segment = active.max(by: { $0.scale < $1.scale }) else {
            return .identity
        }

        let scale = easedScale(segment: segment, time: sourceTime, ease: settings.instant ? 0.02 : settings.ease)
        let target: Vec2
        switch segment.focus {
        case .followCursor:
            target = followedCenter(track: track, segment: segment, until: sourceTime, scale: max(segment.scale, 1))
        case .pinned:
            target = segment.pinnedPoint
        }
        return CameraPose(center: clampCenter(target, scale: scale), scale: scale)
    }

    /// Visible source rectangle for a pose, in normalized capture space.
    public static func visibleRect(for pose: CameraPose) -> Rect2 {
        let scale = max(pose.scale, 1)
        let width = 1 / scale
        let height = 1 / scale
        let center = clampCenter(pose.center, scale: scale)
        return Rect2(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
    }

    private static func easedScale(segment: ZoomSegment, time: Double, ease: Double) -> Double {
        let ease = max(ease, 0.05)
        let into = MathSupport.clamp((time - segment.sourceStart) / ease, 0, 1)
        let outOf = MathSupport.clamp((segment.sourceEnd - time) / ease, 0, 1)
        let amount = min(MathSupport.easeInOut(into), MathSupport.easeInOut(outOf))
        return MathSupport.lerp(1, max(segment.scale, 1), amount)
    }

    /// Walks the cursor from the zoom start so the camera stays still inside a safe
    /// area, then pans only after the pointer leaves that area.
    private static func followedCenter(
        track: CursorTrack,
        segment: ZoomSegment,
        until time: Double,
        scale: Double
    ) -> Vec2 {
        let visible = 1 / max(scale, 1)
        let safe = visible * 0.28
        var center = track.sample(at: segment.sourceStart).position
        var t = segment.sourceStart
        let step = 1.0 / 60.0
        while t < time {
            t = min(time, t + step)
            let cursor = track.sample(at: t).position
            if abs(cursor.x - center.x) > safe {
                center.x = MathSupport.lerp(center.x, cursor.x, 0.18)
            }
            if abs(cursor.y - center.y) > safe {
                center.y = MathSupport.lerp(center.y, cursor.y, 0.18)
            }
            if abs(cursor.x - center.x) > visible * 0.42 || abs(cursor.y - center.y) > visible * 0.42 {
                center = Vec2.lerp(center, cursor, 0.55)
            }
        }
        return center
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
                current.pinnedPoint = Vec2.lerp(current.pinnedPoint, next.pinnedPoint, 0.5)
            } else {
                result.append(current)
                current = next
            }
        }
        result.append(current)
        return result
    }

    private static func average(_ points: [Vec2]) -> Vec2 {
        guard !points.isEmpty else { return Vec2(x: 0.5, y: 0.5) }
        let sum = points.reduce(Vec2.zero, +)
        return sum * (1 / Double(points.count))
    }
}
