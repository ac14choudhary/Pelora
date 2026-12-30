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

    init(url: URL, width: Int, height: Int, fps: Int, includeAudio: Bool) throws {
        outputURL = url
        _ = fps
        try? FileManager.default.removeItem(at: url)
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        // Fragments keep a playable file if the take is interrupted.
        writer.movieFragmentInterval = CMTime(seconds: 2, preferredTimescale: 600)

        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: max(width * height * 6, 2_000_000),
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        ]
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        video.expectsMediaDataInRealTime = true
        if writer.canAdd(video) {
            writer.add(video)
        }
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
            if writer.canAdd(audio) {
                writer.add(audio)
            }
            audioInput = audio
        } else {
            audioInput = nil
        }
    }

    func appendVideo(_ sample: CMSampleBuffer, at seconds: Double) {
        lock.lock()
        defer { lock.unlock() }
        guard !sealed, let videoInput, let adaptor else { return }
        startIfNeeded()
        guard videoInput.isReadyForMoreMediaData else { return }
        guard let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
        let time = CMTime(seconds: max(seconds, 0), preferredTimescale: 600)
        if wroteVideo && CMTimeCompare(time, lastVideoTime) <= 0 { return }
        adaptor.append(buffer, withPresentationTime: time)
        lastVideoTime = time
        lastVideoBuffer = buffer
        wroteVideo = true
    }

    func appendAudio(_ sample: CMSampleBuffer, at seconds: Double) {
        lock.lock()
        defer { lock.unlock() }
        guard !sealed, let audioInput else { return }
        startIfNeeded()
        guard audioInput.isReadyForMoreMediaData else { return }
        let duration = Self.audioDuration(sample)
        let stamped = CMTime(seconds: max(seconds, audioTime.seconds), preferredTimescale: 600)
        var timing = CMSampleTimingInfo(
            duration: duration,
            presentationTimeStamp: stamped,
            decodeTimeStamp: .invalid
        )
        var retimed: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(
            allocator: kCFAllocatorDefault,
            sampleBuffer: sample,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleBufferOut: &retimed
        )
        if let retimed {
            audioInput.append(retimed)
            if duration.isValid && duration.seconds > 0 {
                audioTime = CMTimeAdd(stamped, duration)
            }
        }
    }

    private static func audioDuration(_ sample: CMSampleBuffer) -> CMTime {
        let duration = CMSampleBufferGetDuration(sample)
        if duration.isValid && duration.seconds > 0 {
            return duration
        }
        let count = CMSampleBufferGetNumSamples(sample)
        var rate = 48_000.0
        if let format = CMSampleBufferGetFormatDescription(sample),
           let description = CMAudioFormatDescriptionGetStreamBasicDescription(format) {
            let sampleRate = description.pointee.mSampleRate
            if sampleRate > 0 {
                rate = sampleRate
            }
        }
        return CMTime(seconds: Double(max(count, 1)) / rate, preferredTimescale: 48_000)
    }

    /// Holds the last picture through the end of the take when the screen was still.
    func finish(at seconds: Double) async {
        let shouldFinish = seal(at: seconds)
        guard shouldFinish, writer.status == .writing else { return }
        // A duplicated final frame otherwise inherits the entire preceding still interval.
        writer.endSession(atSourceTime: CMTime(seconds: max(seconds, duration, 1.0 / 600), preferredTimescale: 600))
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
            let end = CMTime(seconds: max(seconds, lastVideoTime.seconds), preferredTimescale: 600)
            if CMTimeCompare(end, lastVideoTime) > 0 {
                startIfNeeded()
                adaptor.append(lastVideoBuffer, withPresentationTime: end)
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

    private func startIfNeeded() {
        guard !started else { return }
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        started = true
    }
}
