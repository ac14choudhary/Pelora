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
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.02, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.02, preferredTimescale: 600)
        return generator
    }
}
