import AVFoundation
import Foundation
import VideoToolbox

/// A sampler belongs to one renderer, which serializes requests. Movie playback
/// and export can reuse a decoder instead of seeking from a keyframe for every frame.
final class MediaSampler {
    private var sources: [URL: Source] = [:]

    // Track metadata is immutable after loading. The reader stays local to its renderer.
    private struct Source {
        let asset: AVURLAsset
        let track: AVAssetTrack
    }

    func prepare(_ url: URL, isolation: isolated (any Actor)? = #isolation) async {
        guard sources[url] == nil, generators[url] == nil else { return }
        let asset = AVURLAsset(url: url)
        if let track = try? await asset.loadTracks(withMediaType: .video).first,
           let transform = try? await track.load(.preferredTransform), transform.isIdentity {
            sources[url] = Source(asset: asset, track: track)
        } else {
            generators[url] = makeGenerator(url)
        }
    }

    private var readers: [URL: ForwardReader] = [:]
    private var recent: URL?
    private var generators: [URL: AVAssetImageGenerator] = [:]

    func image(at seconds: Double, url: URL) -> CGImage? {
        let time = CMTime(seconds: max(seconds, 0), preferredTimescale: 60_000)
        if let source = sources[url], generators[url] == nil {
            if let reader = readers[url], !reader.canAdvance(to: time) {
                readers[url] = nil
            }
            if readers[url] == nil {
                // At most one screen and one camera decoder are held between calls.
                if readers.count >= 2 { readers = readers.filter { $0.key == recent } }
                readers[url] = ForwardReader(asset: source.asset, track: source.track, start: time)
            }
            recent = url
            if let image = readers[url]?.image(at: time) { return image }
            readers[url] = nil
        }

        // AVAssetImageGenerator handles rotated imports and isolated still requests.
        let generator = generators[url] ?? makeGenerator(url)
        generators[url] = generator
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        if let frame = try? generator.copyCGImage(at: time, actualTime: nil) { return frame }
        // A capture may begin after time zero or finish just before the playhead.
        generator.requestedTimeToleranceBefore = .positiveInfinity
        generator.requestedTimeToleranceAfter = .positiveInfinity
        return try? generator.copyCGImage(at: time, actualTime: nil)
    }

    private func makeGenerator(_ url: URL) -> AVAssetImageGenerator {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = .zero
        return generator
    }
}

private final class ForwardReader {
    private let reader: AVAssetReader
    private let output: AVAssetReaderTrackOutput
    private var lastRequest: CMTime
    private var current: CMSampleBuffer?
    private var next: CMSampleBuffer?
    private var cached: CGImage?

    init?(asset: AVURLAsset, track: AVAssetTrack, start: CMTime) {
        guard let reader = try? AVAssetReader(asset: asset) else { return nil }
        self.reader = reader
        lastRequest = start
        output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return nil }
        reader.add(output)
        // Include the sample spanning the seek boundary, including variable-rate stills.
        let begin = max(.zero, start - CMTime(value: 1, timescale: 10))
        reader.timeRange = CMTimeRange(start: begin, duration: .positiveInfinity)
        guard reader.startReading() else { return nil }
        next = output.copyNextSampleBuffer()
    }

    deinit { reader.cancelReading() }

    func canAdvance(to time: CMTime) -> Bool {
        time >= lastRequest && (time - lastRequest).seconds <= 0.5
    }

    func image(at time: CMTime) -> CGImage? {
        lastRequest = time
        while let sample = next, current == nil || sample.presentationTimeStamp <= time {
            current = sample
            next = output.copyNextSampleBuffer()
            cached = nil
        }
        guard reader.status != .failed else { return nil }
        if let cached { return cached }
        guard let buffer = current?.imageBuffer else { return nil }
        var image: CGImage?
        guard VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &image) == noErr else { return nil }
        cached = image
        return image
    }
}
