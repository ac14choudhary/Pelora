import Foundation

public struct CaptionCue: Equatable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var takeID: UUID
    public var sourceStart: Double
    public var sourceEnd: Double
    public var text: String

    public init(
        id: UUID = UUID(),
        takeID: UUID,
        sourceStart: Double,
        sourceEnd: Double,
        text: String
    ) {
        self.id = id
        self.takeID = takeID
        self.sourceStart = sourceStart
        self.sourceEnd = sourceEnd
        self.text = text
    }
}

public enum CaptionEditor {
    public static func cue(at sourceTime: Double, takeID: UUID, cues: [CaptionCue]) -> CaptionCue? {
        cues.first { $0.takeID == takeID && sourceTime >= $0.sourceStart && sourceTime < $0.sourceEnd }
    }

    /// Turns deleted caption lines into source cuts on the timeline.
    public static func applyDeletions(
        cueIDs: Set<UUID>,
        cues: inout [CaptionCue],
        timeline: inout Timeline
    ) {
        let removed = cues.filter { cueIDs.contains($0.id) }
        cues.removeAll { cueIDs.contains($0.id) }
        for cue in removed.sorted(by: { $0.sourceStart > $1.sourceStart }) {
            timeline.cutSource(takeID: cue.takeID, start: cue.sourceStart, end: cue.sourceEnd)
        }
    }

    public static func srt(cues: [CaptionCue], timeline: Timeline) -> String {
        // A source cue can occur more than once and different takes start
        // their own clocks at zero. Sort the final spans on the film clock.
        var entries: [(start: Int, end: Int, text: String)] = []
        for cue in cues {
            let text = cue.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            for span in timeline.outputSpans(takeID: cue.takeID, sourceStart: cue.sourceStart, sourceEnd: cue.sourceEnd) {
                let start = Int((span.start * 1000).rounded())
                let end = max(start + 1, Int((span.end * 1000).rounded()))
                entries.append((start, end, text))
            }
        }
        entries.sort { $0.start < $1.start }
        return entries.enumerated().map { index, entry in
            "\(index + 1)\n\(stamp(entry.start)) --> \(stamp(entry.end))\n\(entry.text)\n"
        }.joined(separator: "\n")
    }

    private static func stamp(_ millis: Int) -> String {
        let seconds = millis / 1000
        return String(format: "%02d:%02d:%02d,%03d", seconds / 3600, seconds / 60 % 60, seconds % 60, millis % 1000)
    }
}
