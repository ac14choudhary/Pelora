import AVFoundation
import CoreImage
import Foundation

final class MediaSampler {
    private var generators: [URL: AVAssetImageGenerator] = [:]

    func image(at seconds: Double, url: URL) -> CGImage? {
        let generator = generators[url] ?? makeGenerator(url)
        generators[url] = generator
        let time = CMTime(seconds: max(seconds, 0), preferredTimescale: 600)
        return try? generator.copyCGImage(at: time, actualTime: nil)
    }

    private func makeGenerator(_ url: URL) -> AVAssetImageGenerator {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = .zero
        // Nearest-frame lookup. A 20 ms window misses frames on 24 fps sources
        // and also misses the first picture when capture starts after the clock.
        generator.requestedTimeToleranceBefore = .positiveInfinity
        generator.requestedTimeToleranceAfter = .positiveInfinity
        return generator
    }
}
