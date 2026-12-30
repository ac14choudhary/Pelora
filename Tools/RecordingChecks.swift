// From the repository root, run
// swiftc -parse-as-library Tools/RecordingChecks.swift App/Pelora/{RecordingClock,MovieWriter,AssetWriterSupport}.swift -o /tmp/pelora-check && /tmp/pelora-check
import AVFoundation
import Foundation

@main
struct RecordingChecks {
    static func main() async throws {
        let clock = RecordingClock()
        clock.start()
        clock.pause()
        let paused = clock.now()
        try await Task.sleep(nanoseconds: 50_000_000)
        precondition(clock.isPaused && abs(clock.now() - paused) < 0.001)
        clock.resume()
        try await Task.sleep(nanoseconds: 20_000_000)
        precondition(!clock.isPaused && clock.now() > paused)

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var buffer: CVPixelBuffer?
        precondition(CVPixelBufferCreate(nil, 320, 180, kCVPixelFormatType_32BGRA, nil, &buffer) == kCVReturnSuccess)
        let image = buffer!
        CVPixelBufferLockBaseAddress(image, [])
        memset(CVPixelBufferGetBaseAddress(image), 0, CVPixelBufferGetBytesPerRow(image) * 180)
        CVPixelBufferUnlockBaseAddress(image, [])
        let format = try CMVideoFormatDescription(imageBuffer: image)
        let timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30),
                                        presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
        let sample = try CMSampleBuffer(imageBuffer: image, formatDescription: format, sampleTiming: timing)
        for count in [0, 1, 3] {
            let url = folder.appendingPathComponent("take-\(count).mov")
            let writer = try MovieWriter(url: url, width: 320, height: 180, fps: 30, includeAudio: false)
            for index in 0..<count {
                writer.appendVideo(sample, at: Double(index) / 30)
                try await Task.sleep(nanoseconds: 35_000_000)
            }
            await writer.finish(at: 2)
            await writer.finish(at: 2)
            if count > 0 {
                let duration = try await AVURLAsset(url: url).load(.duration)
                precondition(abs(duration.seconds - 2) < 0.01, "Incorrect still interval: \(duration.seconds)")
            }
            print("Passed recording stop with \(count) input frames")
        }
    }
}
