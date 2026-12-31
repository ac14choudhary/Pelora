import AVFoundation
import CoreMedia
import Foundation
import ScreenCaptureKit

/// Captures sound from chosen apps while the picture still comes from the display.
final class AppAudioCapture: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "pelora.app-audio")
    private let lock = NSLock()
    private var stream: SCStream?
    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var clock: RecordingClock?
    private var started = false
    private var audioTime = CMTime.zero

    func start(bundleIDs: [String], to url: URL, clock: RecordingClock) async throws {
        self.clock = clock
        started = false
        audioTime = .zero
        try? FileManager.default.removeItem(at: url)
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first else { throw RecorderError.noDisplay }
        let apps = content.applications.filter { bundleIDs.contains($0.bundleIdentifier) }
        guard !apps.isEmpty else { throw RecorderError.audioAppUnavailable }
        let filter = SCContentFilter(display: display, including: apps, exceptingWindows: [])
        let configuration = SCStreamConfiguration()
        configuration.width = 2
        configuration.height = 2
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 2)
        configuration.capturesAudio = true
        configuration.sampleRate = 48_000
        configuration.channelCount = 2
        configuration.excludesCurrentProcessAudio = true

        let writer = try AVAssetWriter(outputURL: url, fileType: .m4a)
        writer.movieFragmentInterval = CMTime(seconds: 2, preferredTimescale: 600)
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 192_000
        ])
        input.expectsMediaDataInRealTime = true
        guard writer.canAdd(input) else { throw RecorderError.writerFailed }
        writer.add(input)
        self.writer = writer
        self.input = input

        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        self.stream = stream
        try await stream.startCapture()
    }

    func stop() async {
        try? await stream?.stopCapture()
        stream = nil
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume() }
        }
        let snapshot = snapshotWriter()
        if snapshot.started, let writer = snapshot.writer, writer.status == .writing {
            snapshot.input?.markAsFinished()
            await AssetWriterSupport.finish(writer)
        }
        clear()
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, let clock, !clock.isPaused, sampleBuffer.isValid else { return }
        lock.lock()
        defer { lock.unlock() }
        guard let writer, let input else { return }
        if !started {
            guard writer.startWriting() else { return }
            writer.startSession(atSourceTime: .zero)
            started = true
        }
        AssetWriterSupport.appendPCM(sampleBuffer, at: clock.now(), to: input, cursor: &audioTime, standalone: true)
    }

    private func snapshotWriter() -> (writer: AVAssetWriter?, input: AVAssetWriterInput?, started: Bool) {
        lock.lock()
        defer { lock.unlock() }
        return (writer, input, started)
    }

    private func clear() {
        lock.lock()
        writer = nil
        input = nil
        clock = nil
        started = false
        lock.unlock()
    }
}
