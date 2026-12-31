import CoreGraphics
import Foundation
import PeloraCore

enum PrivacyScanner {
    #if compiler(>=6.2)
    @concurrent
    #endif
    static func textMasks(
        url: URL, clip: Clip, frameTime: Double?, phrases: [String],
        recognizeText: @Sendable (CGImage, [String], Bool) throws -> [DetectedRegion] = {
            try VisionRedactor.regions(in: $0, phrases: $1, fast: $2)
        },
        progress: @MainActor @Sendable (Double) -> Void
    ) async throws -> (masks: [MaskRegion], usedFallback: Bool) {
        let sampler = MediaSampler()
        var fallback = false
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
                    do {
                        return try recognizeText(image, phrases, fallback)
                    } catch where !fallback {
                        // The accurate model can fail to load for the entire
                        // process. Retry this exact frame with local fast OCR
                        // and use the same engine for the rest of this scan.
                        try Task.checkCancellation()
                        fallback = true
                        return try recognizeText(image, phrases, true)
                    }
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
        return (masks, fallback)
    }

    #if compiler(>=6.2)
    @concurrent
    #endif
    static func faceMasks(
        take: Take, project: URL,
        progress: @MainActor @Sendable (Double) -> Void
    ) async throws -> [MaskRegion] {
        let sampler = MediaSampler()
        var tracks = [(take.screenFile, "face")]
        if let camera = take.cameraFile { tracks.append((camera, "face-camera")) }
        var masks: [MaskRegion] = []
        let step = 0.3
        for (index, track) in tracks.enumerated() {
            let url = project.appendingPathComponent(track.0)
            await sampler.prepare(url)
            var samples: [RegionSample] = []
            for time in stride(from: 0.0, to: take.duration, by: step) {
                try Task.checkCancellation()
                let regions = try autoreleasepool {
                    guard let image = sampler.image(at: time, url: url) else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    return try FaceScanner.regions(in: image, label: track.1)
                }
                samples.append(RegionSample(time: time, regions: regions))
                await progress((Double(index) + min(1, (time + step) / take.duration)) / Double(tracks.count))
            }
            try Task.checkCancellation()
            masks += RegionTracker.masks(takeID: take.id, samples: samples, hold: step)
        }
        return masks
    }
}
