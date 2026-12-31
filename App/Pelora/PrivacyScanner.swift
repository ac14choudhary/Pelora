import CoreGraphics
import Foundation
import PeloraCore

enum PrivacyScanner {
    #if compiler(>=6.2)
    @concurrent
    #endif
    static func textMasks(
        url: URL, clip: Clip, frameTime: Double?, phrases: [String],
        progress: @MainActor @Sendable (Double) -> Void
    ) async throws -> [MaskRegion] {
        let sampler = MediaSampler()
        let step = 0.35
        var time = frameTime ?? clip.sourceStart
        var samples: [RegionSample] = []
        repeat {
            try Task.checkCancellation()
            func recognize() throws -> [DetectedRegion] {
                try autoreleasepool {
                    guard let image = sampler.image(at: time, url: url) else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    return try VisionRedactor.regions(in: image, phrases: phrases)
                }
            }
            let regions: [DetectedRegion]
            do {
                regions = try recognize()
            } catch {
                // A decoder or Vision request can fail during startup. Retry the
                // same sample once, never silently skip a failed privacy check.
                try await Task.sleep(for: .milliseconds(200))
                try Task.checkCancellation()
                regions = try recognize()
            }
            samples.append(RegionSample(time: time, regions: regions))
            time += step
            if frameTime != nil { break }
            await progress(min(1, (time - clip.sourceStart) / max(clip.sourceDuration, step)))
        } while time < clip.sourceEnd
        try Task.checkCancellation()
        // Keep a single-frame cover visible as the editor plays through that moment.
        var masks = RegionTracker.masks(takeID: clip.takeID, samples: samples, hold: step)
        for index in masks.indices {
            masks[index].sourceStart = max(clip.sourceStart, frameTime.map { $0 - 0.4 } ?? masks[index].sourceStart)
            masks[index].sourceEnd = min(clip.sourceEnd, frameTime.map { $0 + 1.2 } ?? masks[index].sourceEnd)
        }
        return masks
    }

    static func faceSamples(
        url: URL,
        sampler: MediaSampler,
        start: Double,
        end: Double,
        label: String = "face",
        step: Double = 0.3
    ) -> [RegionSample] {
        var samples: [RegionSample] = []
        var time = start
        while time <= end {
            if let image = sampler.image(at: time, url: url) {
                let faces = FaceScanner.masks(in: image, takeID: UUID(), sourceTime: time).map {
                    DetectedRegion(rect: $0.rect, label: label)
                }
                samples.append(RegionSample(time: time, regions: faces))
            }
            time += step
        }
        return samples
    }
}
