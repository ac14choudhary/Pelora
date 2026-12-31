// Compile with the PeloraCore module and the InterruptedTake, MovieWriter,
// RecordingClock and AssetWriterSupport sources. No capture devices are opened.
import AVFoundation
import Foundation
import PeloraCore

@main
struct RecorderLifecycleChecks {
    static func main() async throws {
        let files = FileManager.default
        let scratch = CommandLine.arguments.dropFirst().first.map { URL(fileURLWithPath: $0) } ?? files.temporaryDirectory
        let root = scratch.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: root) }
        let film = root.appendingPathComponent("Synthetic.pelora", isDirectory: true)
        let source = try RecordingFolder(in: film)
        let marker = source.directory.appendingPathComponent(InterruptedTake.markerName)
        try Data(#"{"systemPointerInVideo":true}"#.utf8).write(to: marker)
        let movie = source.directory.appendingPathComponent("screen.mov")
        try await writePicture(movie)
        try files.copyItem(at: movie, to: source.directory.appendingPathComponent("camera.mov"))
        try writeSilence(source.directory.appendingPathComponent("microphone.m4a"))
        try writeSilence(source.directory.appendingPathComponent("system.m4a"))
        let cursor = CursorTrack(keys: [KeyEvent(time: 0.2, isShortcut: false, isTyping: true)])
        try JSONEncoder().encode(cursor).write(to: source.directory.appendingPathComponent("cursor.json"))
        let recovered = try await InterruptedTake.recover(in: film)
        let take = recovered.take
        precondition(take.id == source.id && take.pixelWidth == 320 && take.pixelHeight == 180)
        precondition(abs(take.duration - 2) < 0.02 && take.systemPointerInVideo == true && take.cursor == cursor)
        precondition(take.cameraFile?.hasSuffix("/camera.mov") == true)
        precondition(take.microphoneFile?.hasSuffix("/microphone.m4a") == true)
        precondition(take.systemAudioFile?.hasSuffix("/system.m4a") == true)
        precondition(InterruptedTake.unfinishedMovie(in: film) != nil)
        var document = ProjectDocument()
        document.appendRecording(take)
        let manifest = film.appendingPathComponent(ProjectPackage.manifestName)
        try files.createDirectory(at: manifest, withIntermediateDirectories: false)
        do {
            try ProjectPackage.write(document, to: film)
            preconditionFailure("A blocked manifest must fail")
        } catch {
            precondition(files.fileExists(atPath: marker.path))
        }
        try files.removeItem(at: manifest)
        try ProjectPackage.write(document, to: film)
        let retry = try await InterruptedTake.recover(in: film)
        let saved = try ProjectPackage.read(from: film)
        precondition(saved.take(id: retry.take.id)?.cameraVisible == true)
        try retry.markSaved()
        precondition(InterruptedTake.unfinishedMovie(in: film) == nil)
        print("Passed interrupted first take, sidecars, failed save and retry")

        let abandoned = try RecordingFolder(in: film)
        for name in ["screen.mov", "camera.mov", "microphone.m4a", "system.m4a", "cursor.json", InterruptedTake.markerName] {
            try Data([0]).write(to: abandoned.directory.appendingPathComponent(name))
        }
        do {
            _ = try await InterruptedTake.recover(in: film)
            preconditionFailure("An unreadable movie must not become a take")
        } catch {
            precondition(InterruptedTake.unfinishedMovie(in: film) != nil)
        }
        try abandoned.discard()
        precondition(!files.fileExists(atPath: abandoned.directory.path))
        precondition(files.fileExists(atPath: movie.path) && files.fileExists(atPath: manifest.path))

        let redirected = try RecordingFolder(in: film)
        try files.removeItem(at: redirected.directory)
        try files.createSymbolicLink(at: redirected.directory, withDestinationURL: source.directory)
        try Data("{}".utf8).write(to: marker)
        do {
            try redirected.discard()
            preconditionFailure("Discard followed an unrelated directory")
        } catch {
            precondition(files.fileExists(atPath: movie.path) && files.fileExists(atPath: marker.path))
        }
        try retry.markSaved()
        let linked = try RecordingFolder(in: film)
        try Data("{}".utf8).write(to: linked.directory.appendingPathComponent(InterruptedTake.markerName))
        try files.createSymbolicLink(at: linked.directory.appendingPathComponent("screen.mov"), withDestinationURL: movie)
        precondition(InterruptedTake.unfinishedMovie(in: film) == nil)
        print("Passed unreadable movie, isolated discard, and redirected files and folders")
    }

    private static func writePicture(_ url: URL) async throws {
        var buffer: CVPixelBuffer?
        precondition(CVPixelBufferCreate(nil, 320, 180, kCVPixelFormatType_32BGRA, nil, &buffer) == kCVReturnSuccess)
        let image = buffer!
        CVPixelBufferLockBaseAddress(image, [])
        memset(CVPixelBufferGetBaseAddress(image), 0, CVPixelBufferGetBytesPerRow(image) * 180)
        CVPixelBufferUnlockBaseAddress(image, [])
        let timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30),
                                        presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
        let sample = try CMSampleBuffer(imageBuffer: image, formatDescription: CMVideoFormatDescription(imageBuffer: image), sampleTiming: timing)
        let writer = try MovieWriter(url: url, width: 320, height: 180, fps: 30, includeAudio: false)
        writer.appendVideo(sample, at: 0)
        await writer.finish(at: 2)
    }

    private static func writeSilence(_ url: URL) throws {
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1
        ])
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 48_000)!
        buffer.frameLength = buffer.frameCapacity
        buffer.floatChannelData![0].initialize(repeating: 0, count: Int(buffer.frameLength))
        try file.write(from: buffer)
    }
}
