import AppKit
import AVFoundation
import Foundation
import ImageIO
import PeloraCore
import UniformTypeIdentifiers

private final class ExportFramePump: @unchecked Sendable {
    private let document: ProjectDocument
    private let projectDirectory: URL
    private let canvas: CGSize
    private let fps: Int
    private let frameCount: Int
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let progress: @Sendable (Double) -> Void
    private let sampler = MediaSampler()
    private var index = 0
    private var lastBuffer: CVPixelBuffer?
    private var finished = false

    init(
        document: ProjectDocument,
        projectDirectory: URL,
        canvas: CGSize,
        fps: Int,
        frameCount: Int,
        input: AVAssetWriterInput,
        adaptor: AVAssetWriterInputPixelBufferAdaptor,
        progress: @escaping @Sendable (Double) -> Void
    ) {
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
                if lastBuffer == nil {
                    continuation.resume(throwing: RecorderError.writerFailed)
                } else {
                    continuation.resume()
                }
                return
            }
            let time = Double(index) / Double(fps)
            let buffer: CVPixelBuffer?
            if let image = ExportService.renderFrame(
                document: document,
                projectDirectory: projectDirectory,
                time: time,
                canvas: canvas,
                sampler: sampler
            ) {
                buffer = ExportService.pixelBuffer(from: image, width: Int(canvas.width), height: Int(canvas.height))
            } else {
                buffer = lastBuffer
            }
            if let buffer {
                lastBuffer = buffer
                let pts = CMTime(value: CMTimeValue(index), timescale: CMTimeScale(fps))
                adaptor.append(buffer, withPresentationTime: pts)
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
        let canvas = document.export.canvas(aspect: document.style.aspect)
        let size = CGSize(width: canvas.width, height: canvas.height)
        switch document.export.format {
        case .gif:
            try await exportGIF(document: document, projectDirectory: projectDirectory, canvas: size, to: destination, progress: progress)
        case .mp4, .mov:
            try await exportMovie(document: document, projectDirectory: projectDirectory, canvas: size, to: destination, progress: progress)
        }
        if document.export.copyToClipboard {
            copyToClipboard(destination)
        }
    }

    static func copyToClipboard(_ url: URL) {
        let pasteboard = NSPasteboard.general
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
        let silentURL = destination.deletingPathExtension().appendingPathExtension("video-only.mov")
        try? FileManager.default.removeItem(at: silentURL)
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
        try? FileManager.default.removeItem(at: silentURL)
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
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(canvas.width),
            AVVideoHeightKey: Int(canvas.height),
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: document.export.estimatedBitrate(aspect: document.style.aspect)
            ]
        ])
        input.expectsMediaDataInRealTime = false
        writer.add(input)
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(canvas.width),
                kCVPixelBufferHeightKey as String: Int(canvas.height)
            ]
        )
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        guard writer.status == .writing else {
            throw writer.error ?? RecorderError.writerFailed
        }

        let pump = ExportFramePump(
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
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            input.requestMediaDataWhenReady(on: queue) {
                pump.push(continuation: continuation)
            }
        }
        await AssetWriterSupport.finish(writer)
        if writer.status != .completed {
            throw writer.error ?? RecorderError.writerFailed
        }
    }

    fileprivate static func renderFrame(
        document: ProjectDocument,
        projectDirectory: URL,
        time: Double,
        canvas: CGSize,
        sampler: MediaSampler
    ) -> CGImage? {
        guard let moment = document.timeline.locate(outputTime: time),
              let take = document.take(id: moment.clip.takeID) else { return nil }
        let screenURL = projectDirectory.appendingPathComponent(take.screenFile)
        guard let screen = sampler.image(at: moment.sourceTime, url: screenURL) else { return nil }
        let camera: CGImage?
        if let cameraFile = take.cameraFile {
            camera = sampler.image(at: moment.sourceTime, url: projectDirectory.appendingPathComponent(cameraFile))
        } else {
            camera = nil
        }
        let background = backgroundImage(document: document, projectDirectory: projectDirectory)
        return FrameComposer.render(
            screen: screen,
            camera: camera,
            document: document,
            outputTime: time,
            canvas: canvas,
            backgroundImage: background
        )
    }

    private static func backgroundImage(document: ProjectDocument, projectDirectory: URL) -> CGImage? {
        guard document.style.background.kind == .image,
              let file = document.style.background.imageFile else { return nil }
        let url = projectDirectory.appendingPathComponent(file)
        guard let image = NSImage(contentsOf: url) else { return nil }
        var rect = CGRect(origin: .zero, size: image.size)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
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
        let compositionVideo = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        let videoDuration = try await videoAsset.load(.duration)
        try compositionVideo?.insertTimeRange(CMTimeRange(start: .zero, duration: videoDuration), of: videoTrack, at: .zero)

        var cursor = CMTime.zero
        var mixParameters: [AVMutableAudioMixInputParameters] = []
        for clip in document.timeline.clips {
            guard let take = document.take(id: clip.takeID) else { continue }
            let sourceRange = CMTimeRange(
                start: CMTime(seconds: clip.sourceStart, preferredTimescale: 600),
                duration: CMTime(seconds: clip.sourceDuration, preferredTimescale: 600)
            )
            if let params = try await insertAudio(
                from: projectDirectory.appendingPathComponent(take.screenFile),
                range: sourceRange,
                at: cursor,
                speed: clip.speed,
                volume: clip.volume,
                into: composition
            ) {
                mixParameters.append(params)
            }
            if let mic = take.microphoneFile, let params = try await insertAudio(
                from: projectDirectory.appendingPathComponent(mic),
                range: sourceRange,
                at: cursor,
                speed: clip.speed,
                volume: clip.volume,
                into: composition
            ) {
                mixParameters.append(params)
            }
            cursor = CMTimeAdd(cursor, CMTime(seconds: clip.outputDuration, preferredTimescale: 600))
        }

        try? FileManager.default.removeItem(at: destination)
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw RecorderError.writerFailed
        }
        if !mixParameters.isEmpty {
            let mix = AVMutableAudioMix()
            mix.inputParameters = mixParameters
            session.audioMix = mix
        }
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
        let assetDuration = try await asset.load(.duration)
        let available = CMTimeSubtract(assetDuration, range.start)
        guard available.seconds > 0.01 else { return nil }
        let clipped = CMTimeRange(start: range.start, duration: CMTimeMinimum(range.duration, available))
        guard let compositionTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            return nil
        }
        try compositionTrack.insertTimeRange(clipped, of: track, at: cursor)
        let inserted = CMTimeRange(start: cursor, duration: clipped.duration)
        if abs(speed - 1) > 0.01 {
            let scaled = CMTimeMultiplyByFloat64(clipped.duration, multiplier: 1 / max(speed, 0.05))
            compositionTrack.scaleTimeRange(inserted, toDuration: scaled)
        }
        let params = AVMutableAudioMixInputParameters(track: compositionTrack)
        params.setVolume(Float(max(volume, 0)), at: cursor)
        return params
    }

    private static func exportGIF(
        document: ProjectDocument,
        projectDirectory: URL,
        canvas: CGSize,
        to destination: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let fps = min(max(document.export.fps, 8), 15)
        let duration = max(document.timeline.outputDuration, 0.2)
        // GIF delays are stored in hundredths of a second.
        let delay = max(0.02, (100.0 / Double(fps)).rounded() / 100.0)
        let frameCount = max(Int((duration / delay).rounded()), 1)
        try? FileManager.default.removeItem(at: destination)
        guard let destinationRef = CGImageDestinationCreateWithURL(destination as CFURL, UTType.gif.identifier as CFString, frameCount, nil) else {
            throw RecorderError.writerFailed
        }
        let gifProperties = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary
        CGImageDestinationSetProperties(destinationRef, gifProperties)
        let frameProperties = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary
        let sampler = MediaSampler()
        let maxEdge = min(max(canvas.width, canvas.height), 960)
        let scale = maxEdge / max(max(canvas.width, canvas.height), 1)
        let gifSize = CGSize(width: (canvas.width * scale).rounded(), height: (canvas.height * scale).rounded())
        var lastImage: CGImage?
        var wrote = 0
        for index in 0..<frameCount {
            let time = min(Double(index) * delay, max(duration - delay, 0))
            let image = renderFrame(document: document, projectDirectory: projectDirectory, time: time, canvas: gifSize, sampler: sampler) ?? lastImage
            if let image {
                lastImage = image
                CGImageDestinationAddImage(destinationRef, image, frameProperties)
                wrote += 1
            }
            progress(Double(index + 1) / Double(frameCount))
        }
        if wrote == 0 || !CGImageDestinationFinalize(destinationRef) {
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
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }
}
