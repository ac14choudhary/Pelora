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
        cues.first { $0.takeID == takeID && sourceTime >= $0.sourceStart && sourceTime <= $0.sourceEnd }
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
        var lines: [String] = []
        var index = 1
        for cue in cues.sorted(by: { $0.sourceStart < $1.sourceStart }) {
            let spans = timeline.outputSpans(
                takeID: cue.takeID,
                sourceStart: cue.sourceStart,
                sourceEnd: cue.sourceEnd
            )
            for span in spans where span.end > span.start {
                lines.append("\(index)")
                lines.append("\(stamp(span.start)) --> \(stamp(span.end))")
                lines.append(cue.text)
                lines.append("")
                index += 1
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func stamp(_ time: Double) -> String {
        let total = max(0, time)
        let hours = Int(total) / 3600
        let minutes = (Int(total) % 3600) / 60
        let seconds = Int(total) % 60
        let millis = Int((total - MathSupport.floor(total)) * 1000)
        return String(format: "%02d:%02d:%02d,%03d", hours, minutes, seconds, millis)
    }
}
