import AVFoundation
import Foundation
import PeloraCore

enum VideoImporter {
    /// Copy the batch in selection order. The caller commits the manifest only after
    /// all files are usable. Swift 6.0 runs nonisolated async work off the main actor.
    #if compiler(>=6.2)
    @concurrent
    #endif
    static func stage(_ sources: [URL], in project: URL) async throws -> [Take] {
        var staged = [Take]()
        for source in sources {
            do {
                try Task.checkCancellation()
                let take = try await stageMovie(source, in: project)
                staged.append(take)
                try Task.checkCancellation()
            } catch {
                discard(staged, in: project)
                if Task.isCancelled || error is CancellationError { throw CancellationError() }
                throw ImportFailure(filename: source.lastPathComponent, reason: error.localizedDescription)
            }
        }
        return staged
    }

    /// Roll back this call's staged takes if writing the project failed. Never use
    /// an arbitrary manifest path to choose a directory to remove.
    static func discard(_ takes: [Take], in project: URL) {
        guard let root = try? takesDirectory(in: project) else { return }
        for take in takes {
            let prefix = "takes/\(take.id.uuidString)/imported."
            guard take.screenFile.hasPrefix(prefix),
                  !take.screenFile.dropFirst(prefix.count).contains("/") else { continue }
            let folder = root.appendingPathComponent(take.id.uuidString, isDirectory: true)
            try? FileManager.default.removeItem(at: folder)
        }
    }

    private static func takesDirectory(in project: URL) throws -> URL {
        // A project may be opened through an alias, but its takes folder must
        // never redirect copies or rollback into another directory.
        let root = project.resolvingSymlinksInPath().appendingPathComponent("takes", isDirectory: true)
        guard project.isFileURL, root.resolvingSymlinksInPath().path == root.path else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        return root
    }

    private static func stageMovie(_ source: URL, in project: URL) async throws -> Take {
        let files = FileManager.default
        guard source.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        let original = source.resolvingSymlinksInPath()
        guard try original.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true,
              files.isReadableFile(atPath: original.path) else { throw CocoaError(.fileReadNoPermission) }
        let id = UUID()
        let root = try takesDirectory(in: project)
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        let folder = root.appendingPathComponent(id.uuidString, isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        do {
            let ext = original.pathExtension.isEmpty ? "mov" : original.pathExtension
            let destination = folder.appendingPathComponent("imported").appendingPathExtension(ext)
            try files.copyItem(at: original, to: destination)
            try Task.checkCancellation()

            // Validate the actual copy. A standalone film must still play after
            // the source file is moved or its drive is disconnected.
            let asset = AVURLAsset(url: destination, options: [
                AVURLAssetPreferPreciseDurationAndTimingKey: true,
                AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue
            ])
            let (playable, duration) = try await asset.load(.isPlayable, .duration)
            guard playable, duration.seconds.isFinite, duration.seconds > 0,
                  let video = try await asset.loadTracks(withMediaType: .video).first else {
                throw UnsupportedMovie()
            }
            let (size, transform) = try await video.load(.naturalSize, .preferredTransform)
            let bounds = CGRect(origin: .zero, size: size).applying(transform)
            guard let width = Int(exactly: bounds.width.rounded()), width > 0,
                  let height = Int(exactly: bounds.height.rounded()), height > 0 else {
                throw UnsupportedMovie()
            }

            // Metadata alone can be readable even when no frame decodes.
            let generator = AVAssetImageGenerator(asset: asset)
            generator.maximumSize = CGSize(width: 64, height: 64)
            _ = try await generator.image(at: .zero)

            let name = source.deletingPathExtension().lastPathComponent
            return Take(id: id, name: ["", ".", ".."].contains(name) ? "Video" : name,
                        duration: duration.seconds, pixelWidth: width, pixelHeight: height,
                        screenFile: "takes/\(id.uuidString)/\(destination.lastPathComponent)")
        } catch {
            try? files.removeItem(at: folder)
            if error is AVError { throw UnsupportedMovie() }
            throw error
        }
    }

    private struct UnsupportedMovie: LocalizedError {
        var errorDescription: String? { "Choose a playable movie with a video track, such as an MP4 or MOV." }
    }

    private struct ImportFailure: LocalizedError {
        let filename: String
        let reason: String
        var errorDescription: String? { "Couldn’t import “\(filename)”. \(reason)" }
    }
}
