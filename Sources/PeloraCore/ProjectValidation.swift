import Foundation

extension ProjectPackage {
    /// Reject ambiguous timeline references before the editor indexes by ID.
    /// A moved or offline file may still be relinked, but a film can only read
    /// media from its own package.
    static func validate(_ film: ProjectDocument, in directory: URL) throws {
        let takeIDs = Set(film.takes.map(\.id))
        let clips = film.timeline.clips
        guard takeIDs.count == film.takes.count,
              Set(clips.map(\.id)).count == clips.count,
              clips.allSatisfy({ takeIDs.contains($0.takeID) && $0.sourceStart >= 0 &&
                  $0.sourceEnd > $0.sourceStart && $0.speed > 0 }),
              film.timeline.outputDuration.isFinite,
              film.timeline.outputDuration < Double(Int32.max) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        for take in film.takes {
            guard take.duration > 0, take.pixelWidth > 0, take.pixelHeight > 0 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            for path in [take.screenFile, take.cameraFile, take.microphoneFile, take.systemAudioFile].compactMap({ $0 }) {
                _ = try mediaURL(path, in: directory)
            }
        }
        for path in [film.style.background.imageFile, film.resolvedFinish.musicFile].compactMap({ $0 }) {
            _ = try mediaURL(path, in: directory)
        }
    }

    public static func mediaURL(_ path: String, in directory: URL) throws -> URL {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw CocoaError(.fileReadInvalidFileName)
        }
        var url = directory
        for part in parts {
            url = url.appendingPathComponent(String(part))
            if (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil {
                throw CocoaError(.fileReadInvalidFileName)
            }
        }
        return url
    }
}
