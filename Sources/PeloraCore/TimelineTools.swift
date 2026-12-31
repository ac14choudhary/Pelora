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

extension ProjectDocument {
    /// Clips keep their identity and original source boundaries. Re-map
    /// output-timed edits through those same clips when their duration changes.
    public mutating func changeSpeeds(of ids: Set<UUID>, to rate: Double, playhead: Double) -> Double {
        let old = timeline
        let speed = MathSupport.clamp(rate, 0.25, 8)
        for i in timeline.clips.indices where ids.contains(timeline.clips[i].id) {
            timeline.clips[i].speed = speed
        }
        let next = timeline
        func remap(_ time: Double) -> Double {
            guard let moment = old.locate(outputTime: time) else { return 0 }
            let index = moment.clipIndex
            return next.outputStart(ofClipAt: index)
                + (moment.sourceTime - moment.clip.sourceStart) / next.clips[index].speed
        }
        for i in layouts.indices {
            layouts[i].outputStart = remap(layouts[i].outputStart)
            layouts[i].outputEnd = remap(layouts[i].outputEnd)
        }
        if var finish {
            finish.flags = finish.flags.map(remap)
            finish.playhead = remap(finish.playhead)
            self.finish = finish
        }
        return remap(playhead)
    }
}
