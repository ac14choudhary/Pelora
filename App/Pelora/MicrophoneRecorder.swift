import AVFoundation
import CoreMedia
import Foundation

final class MicrophoneRecorder: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "pelora.microphone")
    private let lock = NSLock()
    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var clock: RecordingClock?
    private var started = false
    private var audioTime = CMTime.zero
    private(set) var outputURL: URL?
    private(set) var level: Float = 0

    static func devices() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external],
            mediaType: .audio,
            position: .unspecified
        ).devices
    }

    func start(to url: URL, clock: RecordingClock, deviceID: String? = nil, stereo: Bool = false) throws {
        self.clock = clock
        outputURL = url
        started = false
        audioTime = .zero
        level = 0
        try? FileManager.default.removeItem(at: url)

        session.beginConfiguration()
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        let chosen = deviceID.flatMap { id in Self.devices().first { $0.uniqueID == id } }
        guard let device = chosen ?? AVCaptureDevice.default(for: .audio) else {
            session.commitConfiguration()
            throw RecorderError.microphoneUnavailable
        }
        let deviceInput = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(deviceInput) else {
            session.commitConfiguration()
            throw RecorderError.microphoneUnavailable
        }
        session.addInput(deviceInput)
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: stereo ? 2 : 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else {
            session.commitConfiguration()
            throw RecorderError.microphoneUnavailable
        }
        session.addOutput(output)
        session.commitConfiguration()

        let assetWriter = try AVAssetWriter(outputURL: url, fileType: .m4a)
        assetWriter.movieFragmentInterval = CMTime(seconds: 2, preferredTimescale: 600)
        let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: stereo ? 2 : 1,
            AVEncoderBitRateKey: stereo ? 192_000 : 128_000
        ])
        audioInput.expectsMediaDataInRealTime = true
        if assetWriter.canAdd(audioInput) {
            assetWriter.add(audioInput)
        }
        writer = assetWriter
        input = audioInput
        session.startRunning()
    }

    func stop() async {
        session.stopRunning()
        let snapshot = takeSnapshot()
        if snapshot.started, let writer = snapshot.writer, writer.status == .writing {
            snapshot.input?.markAsFinished()
            await AssetWriterSupport.finish(writer)
        }
        clearWriter()
    }

    private func takeSnapshot() -> (writer: AVAssetWriter?, input: AVAssetWriterInput?, started: Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (writer, input, started)
    }

    private func clearWriter() {
        lock.lock()
        writer = nil
        input = nil
        lock.unlock()
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let clock, !clock.isPaused else { return }
        updateLevel(sampleBuffer)
        lock.lock()
        defer { lock.unlock() }
        guard let writer, let input else { return }
        if !started {
            writer.startWriting()
            writer.startSession(atSourceTime: .zero)
            started = true
        }
        guard input.isReadyForMoreMediaData else { return }
        let duration = Self.audioDuration(sampleBuffer)
        let stamped = CMTime(seconds: max(clock.now(), audioTime.seconds), preferredTimescale: 600)
        var timing = CMSampleTimingInfo(
            duration: duration,
            presentationTimeStamp: stamped,
            decodeTimeStamp: .invalid
        )
        var retimed: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(
            allocator: kCFAllocatorDefault,
            sampleBuffer: sampleBuffer,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleBufferOut: &retimed
        )
        if let retimed {
            input.append(retimed)
            if duration.isValid && duration.seconds > 0 {
                audioTime = CMTimeAdd(stamped, duration)
            }
        }
    }

    private func updateLevel(_ sampleBuffer: CMSampleBuffer) {
        guard let block = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }
        let length = CMBlockBufferGetDataLength(block)
        guard length > 1 else { return }
        var data = [Int16](repeating: 0, count: min(length / 2, 2048))
        let byteCount = data.count * 2
        data.withUnsafeMutableBytes { raw in
            if let base = raw.baseAddress {
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: byteCount, destination: base)
            }
        }
        let peak = data.map { abs(Float($0) / Float(Int16.max)) }.max() ?? 0
        lock.lock()
        level = peak
        lock.unlock()
    }

    private static func audioDuration(_ sampleBuffer: CMSampleBuffer) -> CMTime {
        let duration = CMSampleBufferGetDuration(sampleBuffer)
        if duration.isValid && duration.seconds > 0 {
            return duration
        }
        let count = CMSampleBufferGetNumSamples(sampleBuffer)
        var rate = 48_000.0
        if let format = CMSampleBufferGetFormatDescription(sampleBuffer),
           let description = CMAudioFormatDescriptionGetStreamBasicDescription(format) {
            let sampleRate = description.pointee.mSampleRate
            if sampleRate > 0 {
                rate = sampleRate
            }
        }
        return CMTime(seconds: Double(max(count, 1)) / rate, preferredTimescale: 48_000)
    }
}
