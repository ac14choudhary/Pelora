import AVFoundation
import Foundation
import ImageIO
import PeloraCore

extension PeloraHarness {
    static func renderChecks(root: URL, document: ProjectDocument, project: URL) async throws -> [[String: Any]] {
        let files = FileManager.default
        let folder = root.appendingPathComponent("Render-\(UUID())", isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: folder) }
        var results: [[String: Any]] = []
        func check(_ name: String, _ passed: Bool) {
            results.append(["feature": name, "ok": passed])
        }

        var film = document
        film.export.copyToClipboard = false
        film.export.format = .mov
        film.timeline.clips[0].sourceEnd = 0.25
        film.zoomSettings.enabled = false
        film.cursorStyle.hidden = true
        let sentinel = Data("Already here".utf8)
        let movie = folder.appendingPathComponent("Result.mov")
        let sibling = folder.appendingPathComponent("Result.video-only.mov")
        try sentinel.write(to: movie)
        try sentinel.write(to: sibling)
        try await ExportService.export(document: film, projectDirectory: project, to: movie) { _ in }
        let valid = try await AVURLAsset(url: movie).loadTracks(withMediaType: .video)
        check("Replacing a movie preserves neighboring files", !valid.isEmpty && (try? Data(contentsOf: sibling)) == sentinel)

        func rejected(_ film: ProjectDocument, _ target: URL) async -> Bool {
            do {
                try await ExportService.export(document: film, projectDirectory: project, to: target) { _ in }
                return false
            } catch { return true }
        }

        let link = folder.appendingPathComponent("Link.mov")
        try files.createSymbolicLink(at: link, withDestinationURL: sibling)
        let directory = folder.appendingPathComponent("Folder.mov", isDirectory: true)
        try files.createDirectory(at: directory, withIntermediateDirectories: false)
        let invalid = project.appendingPathComponent("scratch-\(UUID()).mov")
        let blockedFolder = await rejected(film, directory)
        let blockedLink = await rejected(film, link)
        let blockedProject = await rejected(film, invalid)
        check("Exports refuse folders, symlinks and project contents",
              blockedFolder && blockedLink && blockedProject && files.fileExists(atPath: directory.path) &&
              (try? files.destinationOfSymbolicLink(atPath: link.path)) == sibling.path && !files.fileExists(atPath: invalid.path))

        var broken = film
        var missing = film.takes[0]
        missing.id = UUID()
        missing.screenFile = "missing-\(UUID()).mov"
        broken.takes.append(missing)
        broken.timeline.clips.append(Clip(takeID: missing.id, sourceStart: 0, sourceEnd: 0.25))
        for format in [ExportFormat.mov, .gif] {
            broken.export.format = format
            let target = folder.appendingPathComponent("Existing." + format.fileExtension)
            try sentinel.write(to: target)
            let failed = await rejected(broken, target)
            let leftovers = try files.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix(".pelora-export-") }
            check("A missing second clip fails \(format.rawValue) safely without repeating frames",
                  failed && leftovers.isEmpty && (try? Data(contentsOf: target)) == sentinel)
        }

        var gif = film
        gif.export.format = .gif
        gif.export.quality = .standard
        gif.export.gifFPS = 15
        gif.timeline.clips[0].sourceEnd = 1
        let animation = folder.appendingPathComponent("Timing.gif")
        try await ExportService.export(document: gif, projectDirectory: project, to: animation) { _ in }
        guard let source = CGImageSourceCreateWithURL(animation as CFURL, nil) else { throw HarnessError("No test GIF") }
        let count = CGImageSourceGetCount(source)
        let duration = (0..<count).reduce(0.0) { sum, index in
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            return sum + ((gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0)
        }
        check("15 fps GIF uses exactly 15 frames per second without drift", count == 15 && abs(duration - 1) < 0.001)

        let input = project.appendingPathComponent(film.takes[0].screenFile)
        let rotated = folder.appendingPathComponent("Portrait.mov")
        try await rotatedMovie(input: input, output: rotated)
        let preview = MediaSampler(nativeVideo: true)
        let export = MediaSampler()
        await preview.prepare(rotated)
        await export.prepare(rotated)
        let native = preview.videoBuffer(at: 0.1, url: rotated)
        guard let first = preview.image(at: 0.1, url: rotated), let second = export.image(at: 0.1, url: rotated) else {
            throw HarnessError("Couldn’t sample the rotated fixture")
        }
        check("Portrait imports keep their orientation in preview and export",
              native == nil && first.width == 360 && first.height == 640 && rgba(first) == rgba(second))

        guard let picture = makePoster(width: 640, height: 360) else { throw HarnessError("Missing synthetic poster") }
        var camera = film
        camera.takes[0].cameraFile = camera.takes[0].screenFile
        camera.takes[0].cameraVisible = true
        camera.timeline.clips[0].sourceEnd = 2
        var finish = camera.resolvedFinish
        finish.cameraStage = .full
        finish.faceBlurTakes = [camera.takes[0].id]
        finish.cameraDelay = 0.35
        camera.finish = finish
        camera.masks = [MaskRegion(takeID: camera.takes[0].id, sourceStart: 0.2, sourceEnd: 0.4,
                                    rect: Rect2(x: 0.4, y: 0.1, width: 0.2, height: 0.8),
                                    label: "face-camera", blur: true)]
        func pixels(_ film: ProjectDocument, at time: Double) throws -> [UInt8] {
            guard let image = FrameComposer.render(screen: .image(picture), camera: picture, document: film,
                                                    outputTime: time, canvas: CGSize(width: 640, height: 360))
            else { throw HarnessError("Couldn’t render the synthetic camera") }
            return rgba(image)
        }
        let before = try pixels(camera, at: 0.3)
        let delayed = try pixels(camera, at: 0.65)
        camera.masks = []
        let uncovered = try pixels(camera, at: 0.65)
        check("Camera blur follows delayed footage", before == uncovered && delayed != uncovered)
        finish.cameraStage = .split
        camera.finish = finish
        camera.style.webcam.mirrored = false
        let split = try pixels(camera, at: 0.35)
        camera.style.webcam.mirrored = true
        let mirrored = try pixels(camera, at: 0.35)
        check("Split view honors camera mirroring", split != mirrored)

        var sound = film
        let id = sound.takes[0].id
        sound.timeline.clips = [Clip(takeID: id, sourceStart: 0, sourceEnd: 0.7),
                                Clip(takeID: id, sourceStart: 0.7, sourceEnd: 1.1, speed: 2),
                                Clip(takeID: id, sourceStart: 0.5, sourceEnd: 1.1, speed: 2)]
        var audio = sound.resolvedFinish
        audio.clickSounds = true
        sound.finish = audio
        guard let mix = try await ExportService.previewSoundtrack(document: sound, projectDirectory: project),
              let clicks = try await mix.composition.loadTracks(withMediaType: .audio).last else {
            throw HarnessError("Missing synthetic click soundtrack")
        }
        let starts = try await clicks.load(.segments).filter { !$0.isEmpty }.map { $0.timeMapping.target.start.seconds }
        check("Split and repeated clips play clicks once per visible occurrence",
              starts.count == 2 && abs(starts[0] - 0.7) < 0.001 && abs(starts[1] - 1.0) < 0.001)
        return results
    }

    private static func rotatedMovie(input: URL, output: URL) async throws {
        let asset = AVURLAsset(url: input)
        let composition = AVMutableComposition()
        guard let source = try await asset.loadTracks(withMediaType: .video).first,
              let track = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw HarnessError("No source for rotation") }
        try track.insertTimeRange(CMTimeRange(start: .zero, duration: CMTime(value: 1, timescale: 2)), of: source, at: .zero)
        track.preferredTransform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 360, ty: 0)
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough)
        else { throw HarnessError("Couldn’t create rotated movie") }
        session.outputURL = output
        session.outputFileType = .mov
        await withCheckedContinuation { continuation in
            session.exportAsynchronously { continuation.resume() }
        }
        guard session.status == .completed else { throw HarnessError("Failed to generate a rotated movie") }
    }
}
