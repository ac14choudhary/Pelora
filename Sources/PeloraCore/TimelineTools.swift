import Foundation

/// Fractional coordinates keep the visible lanes aligned as the editor resizes.
/// The seek bar always represents the entire film, including offscreen clips.
public struct TimelineViewport: Equatable, Sendable {
    public private(set) var scale = 1.0
    public private(set) var start = 0.0
    public var width: Double { 1 / scale }

    public init() {}

    public mutating func zoom(to requested: Double, around fraction: Double) {
        scale = MathSupport.clamp(requested, 1, 16)
        start = MathSupport.clamp(fraction - width / 2, 0, 1 - width)
    }

    public mutating func reveal(_ fraction: Double) {
        guard fraction < start || fraction > start + width else { return }
        zoom(to: scale, around: fraction)
    }
}

/// A surviving part of a clip, before and after a timeline edit.
private struct RetainedPiece {
    let old: OutputSpan
    let new: OutputSpan

    func map(_ time: Double) -> Double {
        if time <= old.start { return new.start }
        if time >= old.end { return new.end }
        return new.start + (time - old.start) * new.duration / old.duration
    }
}

extension ProjectDocument {
    /// Keep output-timed edits attached to the same footage, even when two
    /// clips use the same source. For a drag, pass the initial document so
    /// reversing direction also restores any temporarily trimmed edits.
    @discardableResult
    public mutating func editTimeline(
        playhead: Double, from original: ProjectDocument? = nil, _ edit: (inout Timeline) -> Void
    ) -> Double {
        let before = original ?? self
        var next = timeline
        next.splitOrigins = [:]
        edit(&next)
        let origins = next.splitOrigins ?? [:]
        next.splitOrigins = nil
        timeline = next

        var previous: [UUID: (clip: Clip, start: Double)] = [:]
        var oldDuration = 0.0
        for clip in before.timeline.clips {
            previous[clip.id] = (clip, oldDuration)
            oldDuration += clip.outputDuration
        }
        var pieces: [RetainedPiece] = []
        var smoothing: [UUID: Bool] = [:]
        var duration = 0.0
        for clip in next.clips {
            defer { duration += clip.outputDuration }
            let id = origins[clip.id] ?? clip.id
            guard let prior = previous[id], prior.clip.takeID == clip.takeID else { continue }
            smoothing[clip.id] = before.finish?.smoothClips[id]
            let start = max(prior.clip.sourceStart, clip.sourceStart)
            let end = min(prior.clip.sourceEnd, clip.sourceEnd)
            guard end > start else { continue }
            func span(in clip: Clip, at offset: Double) -> OutputSpan {
                let speed = max(0.05, clip.speed)
                return OutputSpan(start: offset + (start - clip.sourceStart) / speed,
                                  end: offset + (end - clip.sourceStart) / speed)
            }
            pieces.append(RetainedPiece(old: span(in: prior.clip, at: prior.start),
                                        new: span(in: clip, at: duration)))
        }

        func mapped(_ time: Double) -> Double? {
            if time == oldDuration { return duration }
            return pieces.first { time >= $0.old.start && time < $0.old.end }?.map(time)
        }
        func seek(_ time: Double) -> Double {
            // A playhead inside a cut lands on the next available frame.
            mapped(time) ?? pieces.filter { $0.old.start >= time }.min { $0.old.start < $1.old.start }?.new.start ?? duration
        }
        if var finish, let saved = before.finish {
            finish.flags = pieces.isEmpty ? [] : saved.flags.compactMap(mapped).sorted()
            finish.playhead = seek(saved.playhead)
            finish.smoothClips = smoothing
            self.finish = finish
        }
        layouts = before.layouts.flatMap { layout -> [LayoutSegment] in
            // A reorder can separate two portions of one layout. Do not
            // stretch the layout over the unrelated clip between them.
            var kept: [LayoutSegment] = []
            for piece in pieces {
                let start = max(layout.outputStart, piece.old.start)
                let end = min(layout.outputEnd, piece.old.end)
                guard end > start else { continue }
                let a = piece.map(start), b = piece.map(end)
                if let last = kept.last, abs(last.outputEnd - a) < 0.000_001 {
                    kept[kept.count - 1].outputEnd = b
                } else {
                    var part = layout
                    if !kept.isEmpty { part.id = UUID() }
                    part.outputStart = a
                    part.outputEnd = b
                    kept.append(part)
                }
            }
            return kept
        }
        return seek(playhead)
    }

    public mutating func changeSpeeds(of ids: Set<UUID>, to rate: Double, playhead: Double) -> Double {
        editTimeline(playhead: playhead) { timeline in
            let speed = MathSupport.clamp(rate, 0.25, 8)
            for i in timeline.clips.indices where ids.contains(timeline.clips[i].id) {
                timeline.clips[i].speed = speed
            }
        }
    }
}
