import AVFoundation
import Foundation

final class WebcamRecorder: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "pelora.camera")
    private var writer: MovieWriter?
    private var clock: RecordingClock?
    private(set) var outputURL: URL?

    static func cameras() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external],
            mediaType: .video,
            position: .unspecified
        ).devices
    }

    func start(to url: URL, clock: RecordingClock, height: Int = 720, deviceID: String? = nil) throws {
        self.clock = clock
        outputURL = url
        session.beginConfiguration()
        switch height {
        case 2160: session.sessionPreset = .hd4K3840x2160
        case 1080: session.sessionPreset = .hd1920x1080
        default: session.sessionPreset = .hd1280x720
        }
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }

        let chosen = deviceID.flatMap { id in Self.cameras().first { $0.uniqueID == id } }
        guard let device = chosen ?? AVCaptureDevice.default(for: .video) else {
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
        let width = height == 2160 ? 3840 : (height == 1080 ? 1920 : 1280)
        let resolvedHeight = height == 2160 ? 2160 : (height == 1080 ? 1080 : 720)
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: resolvedHeight
        ]
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else {
            session.commitConfiguration()
            throw RecorderError.cameraUnavailable
        }
        session.addOutput(output)
        session.commitConfiguration()

        writer = try MovieWriter(url: url, width: width, height: resolvedHeight, fps: 30, includeAudio: false)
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
    case deviceUnavailable

    var errorDescription: String? {
        switch self {
        case .cameraUnavailable: return "No camera is available."
        case .microphoneUnavailable: return "No microphone is available."
        case .noDisplay: return "Pelora could not find a display to record."
        case .writerFailed: return "The recording could not be written."
        case .deviceUnavailable: return "No iPhone or iPad is connected."
        }
    }
}
