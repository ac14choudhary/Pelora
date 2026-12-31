import Foundation

public struct SourceSpan: Equatable, Sendable {
    public var start: Double
    public var end: Double

    public init(start: Double, end: Double) {
        self.start = start
        self.end = end
    }
}

public enum TypingPace {
    /// Groups ordinary typing into stretches that are worth speeding up.
    public static func segments(track: CursorTrack, minimumDuration: Double = 0.8, gap: Double = 0.7) -> [SourceSpan] {
        let times = track.keys.filter(\.isTyping).map(\.time).sorted()
        guard let first = times.first else { return [] }
        var spans: [SourceSpan] = []
        var start = first
        var previous = first
        for time in times.dropFirst() {
            if time - previous > gap {
                if previous - start >= minimumDuration {
                    spans.append(SourceSpan(start: start, end: previous))
                }
                start = time
            }
            previous = time
        }
        if previous - start >= minimumDuration {
            spans.append(SourceSpan(start: start, end: previous))
        }
        return spans
    }
}

extension ProjectDocument {
    /// Speed up only the retained typing inside the selected clip. The same
    /// take may appear elsewhere, at a different speed or with different trims.
    public mutating func speedUpTyping(in clipID: UUID, playhead: Double) -> Double? {
        guard let index = timeline.clips.firstIndex(where: { $0.id == clipID }) else { return nil }
        let clip = timeline.clips[index]
        guard clip.speed < 2.5, let take = take(id: clip.takeID) else { return nil }
        let spans = TypingPace.segments(track: take.cursor).filter {
            $0.start < clip.sourceEnd && $0.end > clip.sourceStart
        }
        guard !spans.isEmpty else { return nil }
        return editTimeline(playhead: playhead) { timeline in
            var pieces: [Clip] = []
            var start = clip.sourceStart
            func append(until end: Double, speed: Double) {
                guard end > start else { return }
                var piece = clip
                if !pieces.isEmpty { piece.id = timeline.newPieceID(of: clip) }
                piece.sourceStart = start
                piece.sourceEnd = end
                piece.speed = speed
                pieces.append(piece)
                start = end
            }
            for span in spans {
                append(until: span.start, speed: clip.speed)
                append(until: min(span.end, clip.sourceEnd), speed: 2.5)
            }
            append(until: clip.sourceEnd, speed: clip.speed)
            timeline.clips.replaceSubrange(index...index, with: pieces)
        }
    }
}
