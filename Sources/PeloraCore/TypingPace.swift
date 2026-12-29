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
