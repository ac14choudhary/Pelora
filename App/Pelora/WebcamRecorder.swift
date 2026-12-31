import AVFoundation
import Foundation

final class WebcamRecorder: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "pelora.camera.session", qos: .userInitiated)
    private let queue = DispatchQueue(label: "pelora.camera")
    private var writer: MovieWriter?
    private var clock: RecordingClock?
    private(set) var outputURL: URL?

    static func cameras() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
            mediaType: .video,
            position: .unspecified
        ).devices
    }

    @MainActor
    func makePreview(mirrored: Bool) -> AVCaptureVideoPreviewLayer {
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        if let connection = layer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = mirrored
        }
        return layer
    }

    func start(to url: URL, clock: RecordingClock, height: Int = 720, deviceID: String? = nil) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            sessionQueue.async {
                do {
                    try self.configure(to: url, clock: clock, height: height, deviceID: deviceID)
                    self.session.startRunning()
                    guard self.session.isRunning else { throw RecorderError.cameraUnavailable }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func configure(to url: URL, clock: RecordingClock, height: Int, deviceID: String?) throws {
        self.clock = clock
        outputURL = url
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }

        // Do not silently switch cameras if the selected device disconnects.
        let selected: AVCaptureDevice?
        if let deviceID {
            selected = Self.cameras().first { $0.uniqueID == deviceID }
        } else {
            selected = AVCaptureDevice.default(for: .video)
        }
        guard let device = selected else {
            throw RecorderError.cameraUnavailable
        }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else {
            throw RecorderError.cameraUnavailable
        }
        session.addInput(input)
        let preset: AVCaptureSession.Preset = height == 2160 ? .hd4K3840x2160 :
            (height == 1080 ? .hd1920x1080 : .hd1280x720)
        guard session.canSetSessionPreset(preset) else { throw RecorderError.cameraResolution }
        session.sessionPreset = preset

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
            throw RecorderError.cameraUnavailable
        }
        session.addOutput(output)
        // Mirroring belongs to the preview and editor, never the source file.
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }

        writer = try MovieWriter(url: url, width: width, height: resolvedHeight, fps: 30, includeAudio: false)
    }

    func stop() async {
        let end = clock?.now() ?? 0
        await withCheckedContinuation { continuation in
            sessionQueue.async {
                self.session.stopRunning()
                // Drain callbacks before releasing the writer and its clock.
                self.queue.async { continuation.resume() }
            }
        }
        await writer?.finish(at: end)
        writer = nil
        clock = nil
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
    case cameraResolution
    case audioAppUnavailable
    case invalidArea
    case microphoneUnavailable
    case noDisplay
    case writerFailed
    case deviceUnavailable

    var errorDescription: String? {
        switch self {
        case .cameraUnavailable: return "Couldn’t start the camera. Check the connection and Camera permission."
        case .cameraResolution: return "This camera doesn’t support that size. Choose a lower resolution in Recording options."
        case .audioAppUnavailable: return "The selected app is unavailable. Choose a sound source in Recording options."
        case .invalidArea: return "The recording area must fit inside the display. Choose a smaller area."
        case .microphoneUnavailable: return "Couldn’t start the selected microphone. Check its connection or select another input."
        case .noDisplay: return "Pelora could not find a display to record."
        case .writerFailed: return "The recording could not be written."
        case .deviceUnavailable: return "Couldn’t start the selected device. Check its connection or choose another device."
        }
    }
}
