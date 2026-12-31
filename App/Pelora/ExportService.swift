import AppKit
import AVFoundation
import AVFAudio
import Darwin
import Foundation
import ImageIO
import PeloraCore
import UniformTypeIdentifiers

private enum RenderError: LocalizedError {
    case unsafeDestination, changedDestination, missingFrame(Double)

    var errorDescription: String? {
        switch self {
        case .unsafeDestination:
            return "Choose a regular file outside a Pelora project. Folders and links cannot be replaced."
        case .changedDestination:
            return "The destination changed during export. Choose a new file and try again."
        case .missingFrame(let seconds):
            return String(format: "Couldn’t render the frame at %.2f seconds. Check the source files and try again.", seconds)
        }
    }
}

/// Stage on the destination volume, so publication is a single atomic rename.
/// Never remove a user-chosen path or assume a sibling name is available.
private struct RenderDestination {
    let folder: URL
    let target: URL
    private let original: stat?

    init(_ url: URL, project: URL) throws {
        guard url.isFileURL else { throw RenderError.unsafeDestination }
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath()
        var relation = FileManager.URLRelationship.other
        try FileManager.default.getRelationship(&relation, ofDirectoryAt: project.resolvingSymlinksInPath(), toItemAt: parent)
        guard relation == .other, !parent.pathComponents.contains(where: { $0.lowercased().hasSuffix(".pelora") }),
              url.pathExtension.lowercased() != "pelora" else { throw RenderError.unsafeDestination }
        target = parent.appendingPathComponent(url.lastPathComponent, isDirectory: false)
        original = try Self.existingFile(target)
        folder = parent.appendingPathComponent(".pelora-export-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
    }

    private static func existingFile(_ url: URL) throws -> stat? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else {
            if errno == ENOENT { return nil }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        guard info.st_mode & S_IFMT == S_IFREG else { throw RenderError.unsafeDestination }
        return info
    }

    func publish(_ completed: URL) throws {
        if let original {
            guard let current = try Self.existingFile(target),
                  current.st_ino == original.st_ino, current.st_dev == original.st_dev,
                  current.st_ctimespec.tv_sec == original.st_ctimespec.tv_sec,
                  current.st_ctimespec.tv_nsec == original.st_ctimespec.tv_nsec else {
                throw RenderError.changedDestination
            }
        }
        let flags = original == nil ? UInt32(RENAME_EXCL) : 0
        guard renamex_np(completed.path, target.path, flags) == 0 else {
            if errno == EEXIST { throw RenderError.changedDestination }
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}

private final class ExportFramePump: @unchecked Sendable {
    private let document: ProjectDocument
    private let projectDirectory: URL
    private let canvas: CGSize
    private let fps: Int
    private let frameCount: Int
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let progress: @Sendable (Double) -> Void
    private let sampler: MediaSampler
    private var index = 0
    private var finished = false

    init(
        sampler: MediaSampler,
        document: ProjectDocument,
        projectDirectory: URL,
        canvas: CGSize,
        fps: Int,
        frameCount: Int,
        input: AVAssetWriterInput,
        adaptor: AVAssetWriterInputPixelBufferAdaptor,
        progress: @escaping @Sendable (Double) -> Void
    ) {
        self.sampler = sampler
        self.document = document
        self.projectDirectory = projectDirectory
        self.canvas = canvas
        self.fps = fps
        self.frameCount = frameCount
        self.input = input
        self.adaptor = adaptor
        self.progress = progress
    }

    func push(continuation: CheckedContinuation<Void, Error>) {
        guard !finished else { return }
        while input.isReadyForMoreMediaData {
            if index >= frameCount {
                finished = true
                input.markAsFinished()
                continuation.resume()
                return
            }
            let time = Double(index) / Double(fps)
            let buffer = autoreleasepool { () -> CVPixelBuffer? in
                guard let image = ExportService.renderFrame(
                    document: document, projectDirectory: projectDirectory,
                    time: time, canvas: canvas, sampler: sampler
                ) else { return nil }
                return ExportService.pixelBuffer(from: image, width: Int(canvas.width), height: Int(canvas.height))
            }
            let pts = CMTime(value: CMTimeValue(index), timescale: CMTimeScale(fps))
            guard let buffer, adaptor.append(buffer, withPresentationTime: pts) else {
                finished = true
                input.markAsFinished()
                continuation.resume(throwing: RenderError.missingFrame(time))
                return
            }
            index += 1
            let value = Double(index) / Double(frameCount)
            progress(value)
        }
    }
}

private final class ExportSessionBox: @unchecked Sendable {
    let session: AVAssetExportSession
    init(_ session: AVAssetExportSession) { self.session = session }
}

enum ExportService {
    static func export(
        document: ProjectDocument,
        projectDirectory: URL,
        to destination: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        try Task.checkCancellation()
        let output = try RenderDestination(destination, project: projectDirectory)
        defer { try? FileManager.default.removeItem(at: output.folder) }
        let staged = output.folder.appendingPathComponent("result." + document.export.format.fileExtension)
        let canvas = document.export.canvas(aspect: document.style.aspect)
        let size = CGSize(width: canvas.width, height: canvas.height)
        switch document.export.format {
        case .gif:
            try await exportGIF(document: document, projectDirectory: projectDirectory, canvas: size, to: staged, progress: progress)
        case .mp4, .mov, .prores:
            try await exportMovie(document: document, projectDirectory: projectDirectory, canvas: size, to: staged, progress: progress)
        }
        try Task.checkCancellation()
        try output.publish(staged)
        if document.export.copyToClipboard {
            copyToClipboard(destination)
        }
    }

    static func copyToClipboard(_ url: URL) {
        #if PELORA_HARNESS
        let pasteboard = NSPasteboard(name: .init("Pelora.Private.Test"))
        #else
        let pasteboard = NSPasteboard.general
        #endif
        pasteboard.clearContents()
        pasteboard.writeObjects([url as NSURL])
    }

    private static func exportMovie(
        document: ProjectDocument,
        projectDirectory: URL,
        canvas: CGSize,
        to destination: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let silentURL = destination.deletingLastPathComponent().appendingPathComponent("video.mov")
        try await writeRenderedVideo(
            document: document,
            projectDirectory: projectDirectory,
            canvas: canvas,
            to: silentURL,
            progress: progress
        )
        try await muxAudio(
            videoURL: silentURL,
            document: document,
            projectDirectory: projectDirectory,
            destination: destination,
            fileType: document.export.format == .mp4 ? .mp4 : .mov
        )
    }

    private static func writeRenderedVideo(
        document: ProjectDocument,
        projectDirectory: URL,
        canvas: CGSize,
        to url: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let fps = max(document.export.fps, 1)
        let duration = max(document.timeline.outputDuration, 1.0 / Double(fps))
        let frameCount = max(Int((duration * Double(fps)).rounded()), 1)
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let videoSettings: [String: Any]
        if document.export.format == .prores {
            let codec: AVVideoCodecType
            switch document.export.proresProfile {
            case .lt: codec = .proRes422LT
            case .standard: codec = .proRes422
            case .hq: codec = .proRes422HQ
            case .fourFourFour: codec = .proRes4444
            }
            videoSettings = [
                AVVideoCodecKey: codec,
                AVVideoWidthKey: Int(canvas.width),
                AVVideoHeightKey: Int(canvas.height)
            ]
        } else {
            videoSettings = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(canvas.width),
                AVVideoHeightKey: Int(canvas.height),
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: document.export.estimatedBitrate(aspect: document.style.aspect)
                ]
            ]
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        input.expectsMediaDataInRealTime = false
        guard writer.canAdd(input) else { throw RecorderError.writerFailed }
        writer.add(input)
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(canvas.width),
                kCVPixelBufferHeightKey as String: Int(canvas.height)
            ]
        )
        guard writer.startWriting() else { throw writer.error ?? RecorderError.writerFailed }
        writer.startSession(atSourceTime: .zero)
        guard writer.status == .writing else {
            throw writer.error ?? RecorderError.writerFailed
        }

        let pump = await ExportFramePump(
            sampler: exportSampler(document, projectDirectory),
            document: document,
            projectDirectory: projectDirectory,
            canvas: canvas,
            fps: fps,
            frameCount: frameCount,
            input: input,
            adaptor: adaptor,
            progress: progress
        )
        let queue = DispatchQueue(label: "pelora.export.frames")
        do {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                input.requestMediaDataWhenReady(on: queue) {
                    pump.push(continuation: continuation)
                }
            }
            try Task.checkCancellation()
        } catch {
            if writer.status == .writing { writer.cancelWriting() }
            throw writer.error ?? error
        }
        await AssetWriterSupport.finish(writer)
        if writer.status != .completed {
            throw writer.error ?? RecorderError.writerFailed
        }
    }

    private static func exportSampler(_ document: ProjectDocument, _ directory: URL) async -> MediaSampler {
        let sampler = MediaSampler()
        for take in document.takes where document.timeline.clips.contains(where: { $0.takeID == take.id }) {
            await sampler.prepare(directory.appendingPathComponent(take.screenFile))
            if let camera = take.cameraFile { await sampler.prepare(directory.appendingPathComponent(camera)) }
        }
        return sampler
    }

    static func renderFrame(
        document: ProjectDocument,
        projectDirectory: URL,
        time: Double,
        canvas: CGSize,
        sampler: MediaSampler,
        playbackBuffer: CVPixelBuffer? = nil,
        motionPreview: MotionPreview? = nil
    ) -> CGImage? {
        guard let moment = document.timeline.locate(outputTime: time),
              let take = document.take(id: moment.clip.takeID) else { return nil }
        let screenURL = projectDirectory.appendingPathComponent(take.screenFile)
        let camera: CGImage?
        if document.showsCamera(for: take, atOutputTime: time), let cameraFile = take.cameraFile {
            let cameraTime = FrameComposer.cameraSourceTime(for: moment.sourceTime, delay: document.resolvedFinish.cameraDelay)
            camera = sampler.image(at: cameraTime, url: projectDirectory.appendingPathComponent(cameraFile))
        } else {
            camera = nil
        }
        let background = backgroundImage(document: document, projectDirectory: projectDirectory)
        func compose(_ screen: FrameComposer.Screen) -> CGImage? {
            FrameComposer.render(
                screen: screen,
                motionPreview: motionPreview,
                camera: camera,
                document: document,
                outputTime: time,
                canvas: canvas,
                referenceCanvas: FrameComposer.referenceCanvas(for: document),
                backgroundImage: background
            )
        }
        if let playbackBuffer, let frame = compose(.playback(playbackBuffer)) { return frame }
        // Exports, magnifier, rotated imports and unavailable GPU surfaces.
        guard let screen = sampler.image(at: moment.sourceTime, url: screenURL) else { return nil }
        return compose(.image(screen))
    }

    // Imported images have unique project-relative names. Keep decoded artwork
    // off the filesystem during playback and export.
    private final class ArtworkCache: NSCache<NSURL, CGImage>, @unchecked Sendable {}
    private static let artwork: ArtworkCache = {
        let cache = ArtworkCache()
        cache.totalCostLimit = 128 * 1024 * 1024
        return cache
    }()

    static func backgroundImage(document: ProjectDocument, projectDirectory: URL) -> CGImage? {
        guard document.style.background.kind == .image,
              let file = document.style.background.imageFile else { return nil }
        let url = projectDirectory.appendingPathComponent(file)
        if let image = artwork.object(forKey: url as NSURL) { return image }
        guard let image = NSImage(contentsOf: url) else { return nil }
        var rect = CGRect(origin: .zero, size: image.size)
        guard let result = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        artwork.setObject(result, forKey: url as NSURL, cost: result.bytesPerRow * result.height)
        return result
    }

    private static func muxAudio(
        videoURL: URL,
        document: ProjectDocument,
        projectDirectory: URL,
        destination: URL,
        fileType: AVFileType
    ) async throws {
        let composition = AVMutableComposition()
        let videoAsset = AVURLAsset(url: videoURL)
        guard let videoTrack = try await videoAsset.loadTracks(withMediaType: .video).first else {
            throw RecorderError.writerFailed
        }
        guard let compositionVideo = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw RecorderError.writerFailed }
        let videoDuration = try await videoAsset.load(.duration)
        try compositionVideo.insertTimeRange(CMTimeRange(start: .zero, duration: videoDuration), of: videoTrack, at: .zero)

        // Passthrough preserves the encoded H.264 bitrate, ProRes profile and
        // alpha. It ignores audioMix, so render only the soundtrack first.
        let directory = destination.deletingLastPathComponent()
        let audio = AVMutableComposition()
        let mix = try await addSoundtrack(to: audio, document: document, projectDirectory: projectDirectory,
                                          videoDuration: videoDuration, clickDirectory: directory)
        if let mix, try await audio.load(.duration) > .zero {
            let pcm = document.export.format == .prores
            let url = directory.appendingPathComponent(pcm ? "audio.mov" : "audio.m4a")
            let preset = pcm ? AVAssetExportPresetAppleProRes422LPCM : AVAssetExportPresetAppleM4A
            try await exportComposition(audio, mix: mix, preset: preset, destination: url, fileType: pcm ? .mov : .m4a)
            let asset = AVURLAsset(url: url)
            guard let track = try await asset.loadTracks(withMediaType: .audio).first,
                  let target = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            else { throw RecorderError.writerFailed }
            let range = CMTimeRangeGetIntersection(try await track.load(.timeRange),
                                                   otherRange: CMTimeRange(start: .zero, duration: videoDuration))
            try target.insertTimeRange(range, of: track, at: range.start)
        }
        try await exportComposition(composition, mix: nil, preset: AVAssetExportPresetPassthrough,
                                    destination: destination, fileType: fileType)
    }

    private static func exportComposition(
        _ composition: AVMutableComposition, mix: AVAudioMix?, preset: String, destination: URL, fileType: AVFileType
    ) async throws {
        guard let session = AVAssetExportSession(asset: composition, presetName: preset) else {
            throw RecorderError.writerFailed
        }
        session.audioTimePitchAlgorithm = .spectral
        session.audioMix = mix
        session.outputURL = destination
        session.outputFileType = fileType
        let box = ExportSessionBox(session)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            box.session.exportAsynchronously {
                continuation.resume()
            }
        }
        if box.session.status != .completed {
            throw box.session.error ?? RecorderError.writerFailed
        }
    }

    // AVComposition reads source files lazily. A preview's private click
    // sample must survive until its last player item has been released.
    fileprivate final class ClickFiles: Sendable {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Pelora-\(UUID())", isDirectory: true)

        init() throws {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
        }

        deinit { try? FileManager.default.removeItem(at: directory) }
    }

    private final class PreviewItem: AVPlayerItem {
        let files: ClickFiles?

        init(composition: AVComposition, files: ClickFiles?) {
            self.files = files
            super.init(asset: composition, automaticallyLoadedAssetKeys: nil)
        }
    }

    // AVFoundation finishes building this mix off the main thread. Only the
    // player owns it after publication and no track is mutated during playback.
    final class Soundtrack: @unchecked Sendable {
        let composition: AVComposition
        let mix: AVAudioMix

        private let files: ClickFiles?

        fileprivate init(composition: AVComposition, mix: AVAudioMix, files: ClickFiles?) {
            self.files = files
            self.composition = composition
            self.mix = mix
        }

        @MainActor func playerItem() -> AVPlayerItem {
            let item = PreviewItem(composition: composition, files: files)
            item.audioMix = mix
            item.audioTimePitchAlgorithm = .spectral
            return item
        }
    }

    static func previewSoundtrack(document: ProjectDocument, projectDirectory: URL) async throws -> Soundtrack? {
        let composition = AVMutableComposition()
        let duration = CMTime(seconds: document.timeline.outputDuration, preferredTimescale: 60_000)
        let files = document.resolvedFinish.clickSounds ? try ClickFiles() : nil
        guard let mix = try await addSoundtrack(to: composition, document: document, projectDirectory: projectDirectory,
                                                videoDuration: duration, clickDirectory: files?.directory) else { return nil }
        // A silent last clip must still play to its end.
        let end = try await composition.load(.duration)
        if end < duration {
            composition.insertEmptyTimeRange(CMTimeRange(start: end, end: duration))
        }
        return Soundtrack(composition: composition, mix: mix, files: files)
    }

    private static func addSoundtrack(to composition: AVMutableComposition, document: ProjectDocument,
                                      projectDirectory: URL, videoDuration: CMTime, clickDirectory: URL?) async throws -> AVAudioMix? {
        let finish = document.resolvedFinish
        var cursor = CMTime.zero
        var mixParameters: [AVMutableAudioMixInputParameters] = []
        var cleanedFiles: [URL: URL] = [:]
        for clip in document.timeline.clips {
            try Task.checkCancellation()
            guard let take = document.take(id: clip.takeID) else { continue }
            let sourceRange = CMTimeRange(
                start: CMTime(seconds: clip.sourceStart, preferredTimescale: 60_000),
                duration: CMTime(seconds: clip.sourceDuration, preferredTimescale: 60_000)
            )
            if let params = try await insertAudio(
                from: projectDirectory.appendingPathComponent(take.screenFile),
                range: sourceRange,
                at: cursor,
                speed: clip.speed,
                volume: clip.volume * finish.videoVolume,
                into: composition
            ) {
                mixParameters.append(params)
            }
            if let system = take.systemAudioFile, system != take.screenFile {
                if let params = try await insertAudio(
                    from: projectDirectory.appendingPathComponent(system),
                    range: sourceRange,
                    at: cursor,
                    speed: clip.speed,
                    volume: clip.volume * finish.videoVolume,
                    into: composition
                ) {
                    mixParameters.append(params)
                }
            }
            if let mic = take.microphoneFile {
                let originalMic = projectDirectory.appendingPathComponent(mic)
                var micURL = originalMic
                if finish.cleanVoice {
                    if let cached = cleanedFiles[originalMic] {
                        micURL = cached
                    } else if let cleaned = try? VoiceCleaner.cleanedCopy(of: originalMic) {
                        cleanedFiles[originalMic] = cleaned
                        micURL = cleaned
                    }
                }
                do {
                    if let params = try await insertAudio(
                        from: micURL,
                        range: sourceRange,
                        at: cursor,
                        speed: clip.speed,
                        volume: clip.volume * finish.microphoneVolume,
                        into: composition
                    ) {
                        mixParameters.append(params)
                    }
                } catch {
                    if micURL != originalMic, let params = try await insertAudio(
                        from: originalMic,
                        range: sourceRange,
                        at: cursor,
                        speed: clip.speed,
                        volume: clip.volume * finish.microphoneVolume,
                        into: composition
                    ) {
                        mixParameters.append(params)
                    } else {
                        throw error
                    }
                }
            }
            cursor = CMTimeAdd(cursor, CMTime(seconds: clip.outputDuration, preferredTimescale: 60_000))
        }

        if let music = finish.musicFile {
            try await insertLoopedMusic(
                from: projectDirectory.appendingPathComponent(music),
                duration: videoDuration,
                volume: finish.musicVolume,
                into: composition,
                mixParameters: &mixParameters
            )
        }
        if finish.clickSounds, let clickDirectory {
            try await insertClickSounds(document: document, into: composition, mixParameters: &mixParameters,
                                         directory: clickDirectory, duration: videoDuration)
        }

        guard !mixParameters.isEmpty else { return nil }
        let mix = AVMutableAudioMix()
        mix.inputParameters = mixParameters
        return mix
    }

    private static func insertAudio(
        from url: URL,
        range: CMTimeRange,
        at cursor: CMTime,
        speed: Double,
        volume: Double,
        into composition: AVMutableComposition
    ) async throws -> AVMutableAudioMixInputParameters? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { return nil }
        let available = try await track.load(.timeRange)
        let clipped = CMTimeRangeGetIntersection(range, otherRange: available)
        guard clipped.isValid, !clipped.isEmpty, clipped.duration.seconds > 0 else { return nil }
        // Camera and mic devices can begin after the first screen frame.
        let gap = CMTimeMultiplyByFloat64(clipped.start - range.start, multiplier: 1 / max(speed, 0.05))
        let start = cursor + gap
        guard let compositionTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            return nil
        }
        try compositionTrack.insertTimeRange(clipped, of: track, at: start)
        let inserted = CMTimeRange(start: start, duration: clipped.duration)
        if speed != 1 {
            let scaled = CMTimeMultiplyByFloat64(clipped.duration, multiplier: 1 / max(speed, 0.05))
            compositionTrack.scaleTimeRange(inserted, toDuration: scaled)
        }
        let params = AVMutableAudioMixInputParameters(track: compositionTrack)
        params.setVolume(Float(max(volume, 0)), at: start)
        return params
    }

    private static func exportGIF(
        document: ProjectDocument,
        projectDirectory: URL,
        canvas: CGSize,
        to destination: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let fps = document.export.gifFrameRate
        let duration = max(document.timeline.outputDuration, 0.02)
        let frameCount = max(Int((duration * Double(fps)).rounded()), 1)
        // GIF stores centiseconds. Round cumulative boundaries, not each delay,
        // so 15 fps alternates 6/7 ticks and cannot drift over a long recording.
        let ticks = (duration * 100).rounded()
        guard let destinationRef = CGImageDestinationCreateWithURL(destination as CFURL, UTType.gif.identifier as CFString, frameCount, nil) else {
            throw RecorderError.writerFailed
        }
        let gifProperties = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: max(0, min(65535, document.export.gifRepeats))]] as CFDictionary
        CGImageDestinationSetProperties(destinationRef, gifProperties)
        let sampler = await exportSampler(document, projectDirectory)
        let gifSize = document.export.gifSize(for: canvas)
        var start = 0.0
        for index in 0..<frameCount {
            try Task.checkCancellation()
            let end = (Double(index + 1) * ticks / Double(frameCount)).rounded()
            let delay = (end - start) / 100
            let properties = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary
            try autoreleasepool {
                guard let image = renderFrame(document: document, projectDirectory: projectDirectory, time: start / 100,
                                              canvas: gifSize, sampler: sampler) else { throw RenderError.missingFrame(start / 100) }
                CGImageDestinationAddImage(destinationRef, image, properties)
            }
            start = end
            progress(Double(index + 1) / Double(frameCount))
        }
        if !CGImageDestinationFinalize(destinationRef) {
            throw RecorderError.writerFailed
        }
    }

    fileprivate static func pixelBuffer(from image: CGImage, width: Int, height: Int) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            [
                kCVPixelBufferCGImageCompatibilityKey: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey: true
            ] as CFDictionary,
            &buffer
        )
        guard status == kCVReturnSuccess, let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ) else { return nil }
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }

    private static func insertLoopedMusic(
        from url: URL,
        duration: CMTime,
        volume: Double,
        into composition: AVMutableComposition,
        mixParameters: inout [AVMutableAudioMixInputParameters]
    ) async throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { return }
        let musicDuration = try await asset.load(.duration)
        guard musicDuration.seconds > 0.05 else { return }
        guard let compositionTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            return
        }
        var cursor = CMTime.zero
        while cursor < duration {
            let remaining = CMTimeSubtract(duration, cursor)
            let slice = CMTimeMinimum(musicDuration, remaining)
            try compositionTrack.insertTimeRange(CMTimeRange(start: .zero, duration: slice), of: track, at: cursor)
            cursor = CMTimeAdd(cursor, slice)
        }
        let params = AVMutableAudioMixInputParameters(track: compositionTrack)
        params.setVolume(Float(max(volume, 0)), at: .zero)
        mixParameters.append(params)
    }

    private static func insertClickSounds(
        document: ProjectDocument,
        into composition: AVMutableComposition,
        mixParameters: inout [AVMutableAudioMixInputParameters],
        directory: URL,
        duration: CMTime
    ) async throws {
        // Each occurrence has its own trim and speed. Mapping the whole take to
        // its *first* matching clip duplicated clicks and lost repeated edits.
        var times: [CMTime] = []
        var offset = 0.0
        for clip in document.timeline.clips {
            defer { offset += clip.outputDuration }
            guard let take = document.take(id: clip.takeID) else { continue }
            for click in take.cursor.clicks where click.isDown && click.time >= clip.sourceStart && click.time < clip.sourceEnd {
                let output = offset + (click.time - clip.sourceStart) / max(clip.speed, 0.05)
                let time = CMTime(seconds: output, preferredTimescale: 48_000)
                if time < duration { times.append(time) }
            }
        }
        guard !times.isEmpty else { return }
        times.sort()
        let clickURL = directory.appendingPathComponent("click.caf")
        try writeClick(to: clickURL)
        let asset = AVURLAsset(url: clickURL)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { return }
        let clickDuration = try await asset.load(.duration)
        guard let compositionTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            return
        }
        for index in times.indices {
            let next = index + 1 < times.count ? times[index + 1] : duration
            let length = min(clickDuration, next - times[index])
            guard length > .zero else { continue }
            try compositionTrack.insertTimeRange(CMTimeRange(start: .zero, duration: length), of: track, at: times[index])
        }
        let params = AVMutableAudioMixInputParameters(track: compositionTrack)
        params.setVolume(0.35, at: .zero)
        mixParameters.append(params)
    }

    private static func writeClick(to url: URL) throws {
        let sampleRate = 48_000.0
        let frames = 2_400
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
              let channel = buffer.floatChannelData?[0] else {
            throw RecorderError.writerFailed
        }
        buffer.frameLength = AVAudioFrameCount(frames)
        for index in 0..<frames {
            let t = Double(index) / sampleRate
            let envelope = exp(-t * 48)
            channel[index] = Float(sin(2 * Double.pi * 920 * t) * envelope * 0.45)
        }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
    }
}

extension ExportSpec {
    func gifSize(for canvas: CGSize) -> CGSize {
        let edgeCap: CGFloat = quality == .high ? 1080 : (quality == .draft ? 640 : 960)
        let maxEdge = min(max(canvas.width, canvas.height), edgeCap)
        let scale = maxEdge / max(max(canvas.width, canvas.height), 1)
        return CGSize(width: (canvas.width * scale).rounded(), height: (canvas.height * scale).rounded())
    }
}
