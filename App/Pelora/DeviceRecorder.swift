import AVFoundation
import Foundation

/// Records a USB iPhone or iPad as the picture. Taps are not available, so the take has no pointer track.
final class DeviceRecorder: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "pelora.device")
    private var writer: MovieWriter?
    private var clock: RecordingClock?
    private(set) var pixelWidth = 1080
    private(set) var pixelHeight = 1920

    static func connectedDevices() -> [AVCaptureDevice] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.external],
            mediaType: .video,
            position: .unspecified
        )
        return discovery.devices
    }

    func start(uniqueID: String, to url: URL, clock: RecordingClock) throws {
        self.clock = clock
        session.beginConfiguration()
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        guard let device = Self.connectedDevices().first(where: { $0.uniqueID == uniqueID }) else {
            session.commitConfiguration()
            throw RecorderError.deviceUnavailable
        }
        guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            session.commitConfiguration()
            throw RecorderError.deviceUnavailable
        }
        session.addInput(input)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else {
            session.commitConfiguration()
            throw RecorderError.deviceUnavailable
        }
        session.addOutput(output)
        session.commitConfiguration()

        let dimensions = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        pixelWidth = max(Int(dimensions.width), 2) & ~1
        pixelHeight = max(Int(dimensions.height), 2) & ~1
        writer = try MovieWriter(url: url, width: pixelWidth, height: pixelHeight, fps: 30, includeAudio: false)
        session.startRunning()
        guard session.isRunning else { throw RecorderError.deviceUnavailable }
    }

    func stop() async {
        if session.isRunning { session.stopRunning() }
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume() }
        }
        await writer?.finish(at: clock?.now() ?? 0)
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
