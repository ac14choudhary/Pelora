import Foundation

public struct Take: Equatable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var name: String
    public var duration: Double
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var screenFile: String
    public var cameraFile: String?
    /// Older projects inherit the original stage or layout visibility until edited.
    public var cameraVisible: Bool?
    public var microphoneFile: String?
    public var systemAudioFile: String?
    public var cursor: CursorTrack
    /// True only for screen takes captured with the native pointer baked into the video.
    public var systemPointerInVideo: Bool?

    public init(
        id: UUID = UUID(),
        name: String,
        duration: Double,
        pixelWidth: Int,
        pixelHeight: Int,
        screenFile: String,
        cameraFile: String? = nil,
        microphoneFile: String? = nil,
        systemAudioFile: String? = nil,
        cursor: CursorTrack = CursorTrack(),
        systemPointerInVideo: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.duration = duration
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.screenFile = screenFile
        self.cameraFile = cameraFile
        self.microphoneFile = microphoneFile
        self.systemAudioFile = systemAudioFile
        self.cursor = cursor
        self.systemPointerInVideo = systemPointerInVideo
    }
}

public struct Clip: Equatable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var takeID: UUID
    public var sourceStart: Double
    public var sourceEnd: Double
    public var speed: Double
    public var volume: Double
    public var hideCursor: Bool

    public init(
        id: UUID = UUID(),
        takeID: UUID,
        sourceStart: Double,
        sourceEnd: Double,
        speed: Double = 1,
        volume: Double = 1,
        hideCursor: Bool = false
    ) {
        self.id = id
        self.takeID = takeID
        self.sourceStart = sourceStart
        self.sourceEnd = sourceEnd
        self.speed = speed
        self.volume = volume
        self.hideCursor = hideCursor
    }

    public var sourceDuration: Double { max(0, sourceEnd - sourceStart) }

    public var outputDuration: Double {
        sourceDuration / max(speed, 0.05)
    }
}

public struct LocatedMoment: Equatable, Sendable {
    public var clip: Clip
    public var clipIndex: Int
    public var outputStart: Double
    public var sourceTime: Double
    public var localOutputTime: Double
}

public struct OutputSpan: Equatable, Sendable {
    public var start: Double
    public var end: Double

    public init(start: Double, end: Double) {
        self.start = start
        self.end = end
    }

    public var duration: Double { max(0, end - start) }
}

public struct Timeline: Equatable, Sendable, Codable {
    public var clips: [Clip]

    // Only populated during a ProjectDocument edit. A cut may split the same
    // source range in several repeated clips, each with distinct settings.
    private enum CodingKeys: String, CodingKey { case clips }
    var splitOrigins: [UUID: UUID]?

    mutating func newPieceID(of clip: Clip) -> UUID {
        let id = UUID()
        let origin = splitOrigins?[clip.id] ?? clip.id
        splitOrigins?[id] = origin
        return id
    }

    public init(clips: [Clip] = []) {
        self.clips = clips
    }

    public var outputDuration: Double {
        clips.reduce(0) { $0 + $1.outputDuration }
    }

    public func outputStart(ofClipAt index: Int) -> Double {
        clips.prefix(max(index, 0)).reduce(0) { $0 + $1.outputDuration }
    }

    public func locate(outputTime: Double) -> LocatedMoment? {
        guard !clips.isEmpty else { return nil }
        let time = MathSupport.clamp(outputTime, 0, max(outputDuration, 0))
        var cursor = 0.0
        for (index, clip) in clips.enumerated() {
            let end = cursor + clip.outputDuration
            if time < end || index == clips.count - 1 {
                let local = MathSupport.clamp(time - cursor, 0, clip.outputDuration)
                let source = clip.sourceStart + local * max(clip.speed, 0.05)
                return LocatedMoment(
                    clip: clip,
                    clipIndex: index,
                    outputStart: cursor,
                    sourceTime: min(source, clip.sourceEnd),
                    localOutputTime: local
                )
            }
            cursor = end
        }
        return nil
    }

    /// Maps a source moment on a take onto the edited output, if that moment is still kept.
    public func outputTime(takeID: UUID, sourceTime: Double) -> Double? {
        var cursor = 0.0
        for clip in clips {
            if clip.takeID == takeID && sourceTime >= clip.sourceStart && sourceTime < clip.sourceEnd {
                let local = (sourceTime - clip.sourceStart) / max(clip.speed, 0.05)
                return cursor + local
            }
            cursor += clip.outputDuration
        }
        return nil
    }

    /// Output ranges that still contain any part of a source interval.
    /// A zoom or caption can start before a trim, or end after the take, and still belong on the film.
    public func outputSpans(takeID: UUID, sourceStart: Double, sourceEnd: Double) -> [OutputSpan] {
        guard sourceEnd > sourceStart else { return [] }
        var spans: [OutputSpan] = []
        var cursor = 0.0
        for clip in clips {
            defer { cursor += clip.outputDuration }
            guard clip.takeID == takeID else { continue }
            let start = max(sourceStart, clip.sourceStart)
            let end = min(sourceEnd, clip.sourceEnd)
            guard end - start > 0.000_1 else { continue }
            let speed = max(clip.speed, 0.05)
            spans.append(
                OutputSpan(
                    start: cursor + (start - clip.sourceStart) / speed,
                    end: cursor + (end - clip.sourceStart) / speed
                )
            )
        }
        return spans
    }

    public mutating func appendTake(_ take: Take) {
        guard take.duration > 0, take.duration.isFinite else { return }
        clips.append(Clip(takeID: take.id, sourceStart: 0, sourceEnd: take.duration))
    }

    public mutating func trim(clipID: UUID, sourceStart: Double? = nil, sourceEnd: Double? = nil, takeDuration: Double) {
        guard let index = clips.firstIndex(where: { $0.id == clipID }) else { return }
        guard takeDuration > 0 else { return }
        var clip = clips[index]
        // Short recordings and pieces left by a transcript cut can be shorter
        // than the normal handle spacing. Never extend one past its source.
        let minimum = min(0.05, takeDuration, clip.sourceDuration)
        let limit = sourceStart != nil && sourceEnd != nil ? takeDuration : min(takeDuration, clip.sourceEnd)
        clip.sourceStart = MathSupport.clamp(sourceStart ?? clip.sourceStart, 0, max(0, limit - minimum))
        clip.sourceEnd = MathSupport.clamp(sourceEnd ?? clip.sourceEnd, clip.sourceStart + minimum, takeDuration)
        clips[index] = clip
    }

    @discardableResult
    public mutating func split(atOutputTime time: Double) -> UUID? {
        guard let moment = locate(outputTime: time) else { return nil }
        let clip = moment.clip
        let source = moment.sourceTime
        guard source > clip.sourceStart + 0.04, source < clip.sourceEnd - 0.04 else { return nil }
        var left = clip
        left.sourceEnd = source
        var right = clip
        right.id = newPieceID(of: clip)
        right.sourceStart = source
        clips[moment.clipIndex] = left
        clips.insert(right, at: moment.clipIndex + 1)
        return right.id
    }

    public mutating func delete(clipID: UUID) {
        clips.removeAll { $0.id == clipID }
    }

    public mutating func setSpeed(clipID: UUID, speed: Double) {
        guard let index = clips.firstIndex(where: { $0.id == clipID }) else { return }
        clips[index].speed = MathSupport.clamp(speed, 0.25, 8)
    }

    public mutating func move(clipID: UUID, to index: Int) {
        guard let from = clips.firstIndex(where: { $0.id == clipID }) else { return }
        let clip = clips.remove(at: from)
        let destination = MathSupport.clamp(Double(index), 0, Double(clips.count))
        clips.insert(clip, at: Int(destination))
    }

    /// Removes a source range from every clip of that take. Used by transcript cuts.
    public mutating func cutSource(takeID: UUID, start: Double, end: Double) {
        guard end > start else { return }
        var next: [Clip] = []
        for clip in clips {
            guard clip.takeID == takeID else {
                next.append(clip)
                continue
            }
            if end <= clip.sourceStart || start >= clip.sourceEnd {
                next.append(clip)
                continue
            }
            // Preserve even a single retained frame. The first surviving piece
            // retains selection and its per-clip settings.
            let keepLeft = start > clip.sourceStart + 0.000_001
            if keepLeft {
                var left = clip
                left.sourceEnd = start
                next.append(left)
            }
            if end < clip.sourceEnd - 0.000_001 {
                var right = clip
                if keepLeft { right.id = newPieceID(of: clip) }
                right.sourceStart = end
                next.append(right)
            }
        }
        clips = next
    }
}
