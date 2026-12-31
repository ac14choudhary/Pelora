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
        try await checkDetail(in: folder)
    }

    /// Moving one-pixel strokes stand in for fine type. Feed a fixed clock
    /// and inspect the decoded frames rather than relying on MOV metadata.
    private static func checkDetail(in folder: URL) async throws {
        let width = 1920, height = 1080, fps = 60
        let base = MovieWriter.targetBitRate(width: width, height: height, fps: 30)
        precondition(base == width * height * 6)
        precondition(MovieWriter.targetBitRate(width: width, height: height, fps: fps) == base * 2)
        precondition(MovieWriter.targetBitRate(width: 6016, height: 3384, fps: fps) <= 100_000_000)
        let url = folder.appendingPathComponent("detail.mov")
        let writer = try MovieWriter(url: url, width: width, height: height, fps: fps, includeAudio: false)
        let frames = try (0..<8).map { phase -> CMSampleBuffer in
            var buffer: CVPixelBuffer?
            let status = CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
            precondition(status == kCVReturnSuccess)
            let image = buffer!
            CVPixelBufferLockBaseAddress(image, [])
            let base = CVPixelBufferGetBaseAddress(image)!
            let stride = CVPixelBufferGetBytesPerRow(image)
            let row: [UInt32] = (0..<width).map { $0 % 8 == phase ? 0xFF101010 : 0xFFF0F0F0 }
            row.withUnsafeBytes { line in
                for y in 0..<height {
                    memcpy(base.advanced(by: y * stride), line.baseAddress!, line.count)
                }
            }
            CVPixelBufferUnlockBaseAddress(image, [])
            let format = try CMVideoFormatDescription(imageBuffer: image)
            let timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 60),
                                            presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
            return try CMSampleBuffer(imageBuffer: image, formatDescription: format, sampleTiming: timing)
        }
        for i in 0..<fps {
            // The fixture can run faster than real time. Only the test retries.
            let deadline = ContinuousClock.now + .seconds(2)
            while !writer.appendVideo(frames[i % frames.count], at: Double(i) / Double(fps)) {
                precondition(ContinuousClock.now < deadline, "Frame \(i) was not accepted")
                try await Task.sleep(for: .milliseconds(2))
            }
        }
        await writer.finish(at: 1)
        let asset = AVURLAsset(url: url)
        let track = try await asset.loadTracks(withMediaType: .video)[0]
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        reader.add(output)
        precondition(reader.startReading())
        var index = 0
        while let sample = output.copyNextSampleBuffer(), let image = CMSampleBufferGetImageBuffer(sample) {
            precondition(CVPixelBufferGetWidth(image) == width && CVPixelBufferGetHeight(image) == height)
            let expected = CMTime(value: Int64(index), timescale: CMTimeScale(fps))
            precondition(sample.presentationTimeStamp == expected, "Incorrect frame time at \(index)")
            CVPixelBufferLockBaseAddress(image, .readOnly)
            let row = CVPixelBufferGetBaseAddress(image)!.advanced(by: height / 2 * CVPixelBufferGetBytesPerRow(image))
                .assumingMemoryBound(to: UInt8.self)
            var contrast = 0
            for x in stride(from: index % 8, to: width - 1, by: 8) {
                contrast += Int(row[(x + 1) * 4]) - Int(row[x * 4])
            }
            CVPixelBufferUnlockBaseAddress(image, .readOnly)
            precondition(contrast > 180 * (width / 8 - 1), "Lost fine detail in frame \(index)")
            index += 1
        }
        precondition(index == fps && reader.status == .completed)
        print("Passed \(width)×\(height) decoded one-pixel detail at \(fps) fps")
    }
}
