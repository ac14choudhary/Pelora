import AVFoundation
import Foundation

final class WebcamRecorder: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "pelora.camera")
    private var writer: MovieWriter?
    private var clock: RecordingClock?
    private(set) var outputURL: URL?

    func start(to url: URL, clock: RecordingClock) throws {
        self.clock = clock
        outputURL = url
        session.beginConfiguration()
        session.sessionPreset = .hd1280x720
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }

        guard let device = AVCaptureDevice.default(for: .video) else {
            session.commitConfiguration()
            throw RecorderError.cameraUnavailable
        }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else {
            session.commitConfiguration()
            throw RecorderError.cameraUnavailable
        }
        session.addInput(input)

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: 1280,
            kCVPixelBufferHeightKey as String: 720
        ]
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else {
            session.commitConfiguration()
            throw RecorderError.cameraUnavailable
        }
        session.addOutput(output)
        session.commitConfiguration()

        writer = try MovieWriter(url: url, width: 1280, height: 720, fps: 30, includeAudio: false)
        session.startRunning()
    }

    func stop() async {
        session.stopRunning()
        await writer?.finish(at: clock?.now() ?? 0)
        writer = nil
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let clock, !clock.isPaused else { return }
        writer?.appendVideo(sampleBuffer, at: clock.now())
    }
}

enum RecorderError: LocalizedError {
    case cameraUnavailable
    case microphoneUnavailable
    case noDisplay
    case writerFailed

    var errorDescription: String? {
        switch self {
        case .cameraUnavailable: return "No camera is available."
        case .microphoneUnavailable: return "No microphone is available."
        case .noDisplay: return "Pelora could not find a display to record."
        case .writerFailed: return "The recording could not be written."
        }
    }
}
