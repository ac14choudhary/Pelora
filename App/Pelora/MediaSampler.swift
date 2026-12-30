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

    // Keep decoder surfaces in their native video format during editor playback.
    // Export and still-image consumers retain the full-resolution BGRA path.
    private let nativeVideo: Bool

    init(nativeVideo: Bool = false) {
        self.nativeVideo = nativeVideo
    }

    private func reader(at time: CMTime, url: URL) -> ForwardReader? {
        if let source = sources[url], generators[url] == nil {
            if let reader = readers[url], !reader.canAdvance(to: time) {
                readers[url] = nil
            }
            if readers[url] == nil {
                // At most one screen and one camera decoder are held between calls.
                if readers.count >= 2 { readers = readers.filter { $0.key == recent } }
                readers[url] = ForwardReader(asset: source.asset, track: source.track, start: time, native: nativeVideo)
            }
            recent = url
            return readers[url]
        }

        return nil
    }

    func videoBuffer(at seconds: Double, url: URL) -> CVPixelBuffer? {
        let time = CMTime(seconds: max(seconds, 0), preferredTimescale: 60_000)
        return reader(at: time, url: url)?.buffer(at: time)
    }

    func image(at seconds: Double, url: URL) -> CGImage? {
        let time = CMTime(seconds: max(seconds, 0), preferredTimescale: 60_000)
        if let image = reader(at: time, url: url)?.image(at: time) { return image }
        readers[url] = nil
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

    init?(asset: AVURLAsset, track: AVAssetTrack, start: CMTime, native: Bool) {
        guard let reader = try? AVAssetReader(asset: asset) else { return nil }
        self.reader = reader
        lastRequest = start
        let pixelFormat = native ? kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange : kCVPixelFormatType_32BGRA
        var settings: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: pixelFormat]
        if native { settings[kCVPixelBufferIOSurfacePropertiesKey as String] = [:] as [String: Any] }
        output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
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

    func buffer(at time: CMTime) -> CVPixelBuffer? {
        lastRequest = time
        while let sample = next, current == nil || sample.presentationTimeStamp <= time {
            current = sample
            next = output.copyNextSampleBuffer()
            cached = nil
        }
        guard reader.status != .failed else { return nil }
        return current?.imageBuffer
    }

    func image(at time: CMTime) -> CGImage? {
        guard let buffer = buffer(at: time) else { return nil }
        if let cached { return cached }
        var image: CGImage?
        guard VTCreateCGImageFromCVPixelBuffer(buffer, options: nil, imageOut: &image) == noErr else { return nil }
        cached = image
        return image
    }
}
