import CoreGraphics
import Foundation
import PeloraCore
import Vision

enum PrivacyScanner {
    static func sensitiveSamples(url: URL, sampler: MediaSampler, start: Double, end: Double, step: Double = 0.35) -> [RegionSample] {
        var samples: [RegionSample] = []
        var time = start
        while time <= end {
            if let image = sampler.image(at: time, url: url) {
                samples.append(RegionSample(time: time, regions: sensitiveRegions(in: image)))
            }
            time += step
        }
        return samples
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

    private static func sensitiveRegions(in image: CGImage) -> [DetectedRegion] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([request])
        var regions: [DetectedRegion] = []
        for observation in request.results ?? [] {
            guard let text = observation.topCandidates(1).first?.string else { continue }
            let hits = RedactionScanner.scan(text)
            guard !hits.isEmpty else { continue }
            let box = observation.boundingBox
            regions.append(
                DetectedRegion(
                    rect: Rect2(
                        x: box.origin.x,
                        y: 1 - box.origin.y - box.height,
                        width: box.width,
                        height: box.height
                    ),
                    label: hits.map(\.kind.rawValue).joined(separator: ", ")
                )
            )
        }
        return regions
    }
}
