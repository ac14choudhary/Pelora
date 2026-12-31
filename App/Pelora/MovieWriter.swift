import AVFoundation
import CoreMedia
import CoreVideo
import Foundation

/// Writes one media file. Presentation times follow the recording clock so
/// cursor samples, camera frames, and the screen movie share one timeline.
/// A pause simply stops new samples; the next sample continues from the clock.
final class MovieWriter: @unchecked Sendable {
    private let lock = NSLock()
    private let writer: AVAssetWriter
    private let videoInput: AVAssetWriterInput?
    private let audioInput: AVAssetWriterInput?
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var started = false
    private var sealed = false
    private var lastVideoTime = CMTime.zero
    private var lastVideoBuffer: CVPixelBuffer?
    private var audioTime = CMTime.zero
    private var wroteVideo = false
    let outputURL: URL

    // Preserve fractional frame times. Truncating seconds to 600 ticks per
    // second made frames like 22/60 arrive a full tick early.
    private static let videoTimeScale: CMTimeScale = 60_000
    private static func timestamp(_ seconds: Double) -> CMTime {
        let ticks = (max(0, seconds) * Double(videoTimeScale)).rounded()
        return CMTime(value: Int64(ticks), timescale: videoTimeScale)
    }

    /// Keep the existing 30 fps camera budget. At 60 fps a dense desktop
    /// needs more bits for scrolling text. Limit the increase on large displays.
    static func targetBitRate(width: Int, height: Int, fps: Int) -> Int {
        let base = width * height * 6
        let extraFrames = min(30, max(0, fps - 30))
        let extra = min(base, 16_000_000) * extraFrames / 30
        return min(max(base, 2_000_000) + extra, 100_000_000)
    }

    init(url: URL, width: Int, height: Int, fps: Int, includeAudio: Bool) throws {
        outputURL = url
        let frameRate = max(1, fps)
        try? FileManager.default.removeItem(at: url)
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        // Fragments keep a playable file if the take is interrupted.
        writer.movieFragmentInterval = CMTime(seconds: 2, preferredTimescale: 600)

        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: Self.targetBitRate(width: width, height: height, fps: frameRate),
                // AutoLevel needs the actual capture rate. The recording clock
                // still determines timestamps, including gaps on static screens.
                AVVideoExpectedSourceFrameRateKey: frameRate,
                AVVideoMaxKeyFrameIntervalKey: 2 * frameRate,
                AVVideoMaxKeyFrameIntervalDurationKey: 2.0,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        ]
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        video.expectsMediaDataInRealTime = true
        video.mediaTimeScale = Self.videoTimeScale
        guard writer.canAdd(video) else { throw AVError(.operationNotSupportedForAsset) }
        writer.add(video)
        videoInput = video
        adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: video,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )

        if includeAudio {
            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: 192_000
            ]
            let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            audio.expectsMediaDataInRealTime = true
            guard writer.canAdd(audio) else { throw AVError(.operationNotSupportedForAsset) }
            writer.add(audio)
            audioInput = audio
        } else {
            audioInput = nil
        }
    }

    @discardableResult
    func appendVideo(_ sample: CMSampleBuffer, at seconds: Double) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !sealed, let videoInput, let adaptor, let buffer = CMSampleBufferGetImageBuffer(sample),
              startIfNeeded(), videoInput.isReadyForMoreMediaData else { return false }
        let time = Self.timestamp(seconds)
        guard !wroteVideo || CMTimeCompare(time, lastVideoTime) > 0,
              adaptor.append(buffer, withPresentationTime: time) else { return false }
        lastVideoTime = time
        lastVideoBuffer = buffer
        wroteVideo = true
        return true
    }

    func appendAudio(_ sample: CMSampleBuffer, at seconds: Double) {
        lock.lock()
        defer { lock.unlock() }
        guard !sealed, let audioInput, startIfNeeded() else { return }
        AssetWriterSupport.appendPCM(sample, at: seconds, to: audioInput, cursor: &audioTime, standalone: false)
    }

    /// Holds the last picture through the end of the take when the screen was still.
    func finish(at seconds: Double) async {
        let shouldFinish = seal(at: seconds)
        guard shouldFinish, writer.status == .writing else { return }
        // A duplicated final frame otherwise inherits the entire preceding still interval.
        writer.endSession(atSourceTime: Self.timestamp(max(seconds, duration, 1.0 / 600)))
        videoInput?.markAsFinished()
        audioInput?.markAsFinished()
        await AssetWriterSupport.finish(writer)
    }

    private func seal(at seconds: Double) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !sealed else { return false }
        sealed = true
        guard started, writer.status == .writing, wroteVideo else {
            if writer.status == .writing { writer.cancelWriting() }
            return false
        }
        if let adaptor, let videoInput, let lastVideoBuffer, videoInput.isReadyForMoreMediaData {
            let end = Self.timestamp(max(seconds, lastVideoTime.seconds))
            if CMTimeCompare(end, lastVideoTime) > 0, adaptor.append(lastVideoBuffer, withPresentationTime: end) {
                lastVideoTime = end
            }
        }
        return true
    }

    var duration: Double {
        lock.lock()
        defer { lock.unlock() }
        return max(lastVideoTime.seconds, audioTime.seconds)
    }

    private func startIfNeeded() -> Bool {
        if started { return writer.status == .writing }
        guard writer.status == .unknown, writer.startWriting() else { return false }
        writer.startSession(atSourceTime: .zero)
        started = true
        return true
    }
}
