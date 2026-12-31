import AVFoundation
import Foundation
import PeloraCore

/// Only a directory created for this recording may be discarded.
struct RecordingFolder {
    let id = UUID()
    let directory: URL
    private let number: UInt64

    init(in project: URL) throws {
        let files = FileManager.default
        let root = project.resolvingSymlinksInPath().appendingPathComponent("takes", isDirectory: true)
        guard project.isFileURL, root.resolvingSymlinksInPath().path == root.path else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        directory = root.appendingPathComponent(id.uuidString, isDirectory: true)
        try files.createDirectory(at: directory, withIntermediateDirectories: false)
        number = try Self.fileNumber(directory)
    }

    private static func fileNumber(_ directory: URL) throws -> UInt64 {
        let info = try FileManager.default.attributesOfItem(atPath: directory.path)
        guard info[.type] as? FileAttributeType == .typeDirectory,
              let number = info[.systemFileNumber] as? NSNumber else { throw CocoaError(.fileWriteUnknown) }
        return number.uint64Value
    }

    func discard() throws {
        guard directory.resolvingSymlinksInPath().path == directory.standardizedFileURL.path,
              try Self.fileNumber(directory) == number else { throw CocoaError(.fileWriteInvalidFileName) }
        // Never recursively delete an unexpected directory, even within this take.
        let files = FileManager.default
        let known: Set<String> = ["screen.mov", "camera.mov", "microphone.m4a", "system.m4a", "cursor.json", InterruptedTake.markerName]
        let contents = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        guard contents.allSatisfy({ known.contains($0.lastPathComponent) && InterruptedTake.isRegular($0) }) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        for file in contents where file.lastPathComponent != InterruptedTake.markerName {
            try files.removeItem(at: file)
        }
        try InterruptedTake.removeMarker(in: directory)
        guard rmdir(directory.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }
}

struct FinishedTake {
    let take: Take
    let directory: URL

    /// A marker is a recovery promise until the manifest has been committed.
    func markSaved() throws {
        try InterruptedTake.removeMarker(in: directory)
    }
}

enum InterruptedTake {
    static let markerName = "in-progress.json"

    fileprivate static func isRegular(_ file: URL) -> Bool {
        let info = try? FileManager.default.attributesOfItem(atPath: file.path)
        return info?[.type] as? FileAttributeType == .typeRegular
    }

    fileprivate static func removeMarker(in directory: URL) throws {
        let marker = directory.appendingPathComponent(markerName)
        guard FileManager.default.fileExists(atPath: marker.path) else { return }
        guard directory.resolvingSymlinksInPath().path == directory.standardizedFileURL.path, isRegular(marker) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        try FileManager.default.removeItem(at: marker)
    }

    private static func candidates(in film: URL) -> [URL] {
        let takes = film.standardizedFileURL.appendingPathComponent("takes", isDirectory: true)
        guard film.isFileURL, takes.resolvingSymlinksInPath().path == takes.path,
              let folders = try? FileManager.default.contentsOfDirectory(at: takes, includingPropertiesForKeys: nil)
        else { return [] }
        return folders.filter { folder in
            folder.resolvingSymlinksInPath().path == folder.standardizedFileURL.path &&
                isRegular(folder.appendingPathComponent(markerName)) &&
                isRegular(folder.appendingPathComponent("screen.mov"))
        }
    }

    static func unfinishedMovie(in film: URL) -> URL? {
        candidates(in: film).first?.appendingPathComponent("screen.mov")
    }

    private static func asset(_ file: URL) -> AVURLAsset {
        AVURLAsset(url: file, options: [AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue])
    }

    static func hasMedia(_ kind: AVMediaType, in file: URL) async -> Bool {
        guard isRegular(file),
              let track = try? await asset(file).loadTracks(withMediaType: kind).first,
              let range = try? await track.load(.timeRange) else { return false }
        return range.duration.seconds.isFinite && range.duration.seconds > 0
    }

    static func recover(in film: URL) async throws -> FinishedTake {
        for folder in candidates(in: film) {
            let screen = asset(folder.appendingPathComponent("screen.mov"))
            guard let duration = try? await screen.load(.duration).seconds, duration.isFinite, duration > 0,
                  let track = try? await screen.loadTracks(withMediaType: .video).first,
                  let size = try? await track.load(.naturalSize), size.width > 0, size.height > 0 else { continue }
            let probe = AVAssetImageGenerator(asset: screen)
            probe.maximumSize = CGSize(width: 32, height: 32)
            guard (try? await probe.image(at: .zero)) != nil else { continue }

            let path = "takes/\(folder.lastPathComponent)/"
            let camera = await hasMedia(.video, in: folder.appendingPathComponent("camera.mov"))
            let voice = await hasMedia(.audio, in: folder.appendingPathComponent("microphone.m4a"))
            let system: String?
            if await hasMedia(.audio, in: folder.appendingPathComponent("system.m4a")) {
                system = path + "system.m4a"
            } else {
                system = await hasMedia(.audio, in: folder.appendingPathComponent("screen.mov")) ? path + "screen.mov" : nil
            }
            var cursor = CursorTrack()
            let cursorFile = folder.appendingPathComponent("cursor.json")
            if isRegular(cursorFile), let data = try? Data(contentsOf: cursorFile),
               let track = try? JSONDecoder().decode(CursorTrack.self, from: data) {
                cursor = track
            }
            let marker = try? Data(contentsOf: folder.appendingPathComponent(markerName))
            let flags = marker.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let take = Take(
                id: UUID(uuidString: folder.lastPathComponent) ?? UUID(),
                name: "Recovered take", duration: duration,
                pixelWidth: Int(size.width), pixelHeight: Int(size.height),
                screenFile: path + "screen.mov",
                cameraFile: camera ? path + "camera.mov" : nil,
                microphoneFile: voice ? path + "microphone.m4a" : nil,
                systemAudioFile: system, cursor: cursor,
                systemPointerInVideo: flags?["systemPointerInVideo"] as? Bool
            )
            return FinishedTake(take: take, directory: folder)
        }
        throw CocoaError(.fileReadCorruptFile, userInfo: [
            NSLocalizedDescriptionKey: "No playable interrupted recording was found. The original files were kept."
        ])
    }
}
