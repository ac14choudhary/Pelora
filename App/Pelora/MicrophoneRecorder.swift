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
    private var peakLevel: Float = 0
    var level: Float { lock.withLock { peakLevel } }

    static func devices() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external],
            mediaType: .audio,
            position: .unspecified
        ).devices
    }

    func start(to url: URL, clock: RecordingClock, deviceID: String? = nil, stereo: Bool = false) throws {
        self.clock = clock

        session.beginConfiguration()
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        let selected: AVCaptureDevice?
        if let deviceID {
            selected = Self.devices().first { $0.uniqueID == deviceID }
        } else {
            selected = AVCaptureDevice.default(for: .audio)
        }
        guard let device = selected else {
            session.commitConfiguration()
            throw RecorderError.microphoneUnavailable
        }
        guard let deviceInput = try? AVCaptureDeviceInput(device: device) else {
            session.commitConfiguration()
            throw RecorderError.microphoneUnavailable
        }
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

        try prepareWriter(to: url, stereo: stereo)
        session.startRunning()
        guard session.isRunning else { throw RecorderError.microphoneUnavailable }
    }

    func prepareWriter(to url: URL, stereo: Bool) throws {
        outputURL = url
        started = false
        audioTime = .zero
        lock.withLock { peakLevel = 0 }
        try? FileManager.default.removeItem(at: url)
        let assetWriter = try AVAssetWriter(outputURL: url, fileType: .m4a)
        assetWriter.movieFragmentInterval = CMTime(seconds: 2, preferredTimescale: 600)
        let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: stereo ? 2 : 1,
            AVEncoderBitRateKey: stereo ? 192_000 : 128_000
        ])
        audioInput.expectsMediaDataInRealTime = true
        guard assetWriter.canAdd(audioInput) else { throw RecorderError.writerFailed }
        assetWriter.add(audioInput)
        writer = assetWriter
        input = audioInput
    }

    func stop() async {
        if session.isRunning { session.stopRunning() }
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume() }
        }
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
        clock = nil
        started = false
        peakLevel = 0
        lock.unlock()
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let clock, !clock.isPaused else { return }
        append(sampleBuffer, at: clock.now())
    }

    func append(_ sampleBuffer: CMSampleBuffer, at elapsed: Double) {
        guard CMSampleBufferDataIsReady(sampleBuffer), CMSampleBufferGetNumSamples(sampleBuffer) > 0 else { return }
        updateLevel(sampleBuffer)
        lock.lock()
        defer { lock.unlock() }
        guard let writer, let input else { return }
        if !started {
            guard writer.startWriting() else { return }
            writer.startSession(atSourceTime: .zero)
            started = true
        }
        AssetWriterSupport.appendPCM(sampleBuffer, at: elapsed, to: input, cursor: &audioTime, standalone: true)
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
        let peak = data.reduce(Float(0)) { max($0, abs(Float($1)) / Float(Int16.max)) }
        lock.withLock { peakLevel = peak }
    }
}
