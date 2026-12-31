import Foundation
import PeloraCore

enum FilmMedia {
    /// Undo and saved manifests may still need the old file. Each addition
    /// therefore owns a separate file, even if the source name is identical.
    static func add(_ source: URL, to project: URL, folder: String) throws -> String {
        let root = try ProjectPackage.mediaURL(folder, in: project)
        let files = FileManager.default
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        let original = source.resolvingSymlinksInPath()
        guard try original.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        let name = UUID().uuidString
        let destination = original.pathExtension.isEmpty ? root.appendingPathComponent(name) :
            root.appendingPathComponent(name).appendingPathExtension(original.pathExtension)
        try files.copyItem(at: original, to: destination)
        return folder + "/" + destination.lastPathComponent
    }

    static func extract(_ takes: [Take], from project: URL, to folder: URL) throws {
        let files = FileManager.default
        for take in takes {
            let cleaned = take.name.replacingOccurrences(of: "/", with: "-")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let name = ["", ".", ".."].contains(cleaned) ? "Take" : cleaned
            var number = 1
            var destination = folder.appendingPathComponent(name, isDirectory: true)
            while files.fileExists(atPath: destination.path) {
                number += 1
                destination = folder.appendingPathComponent("\(name) \(number)", isDirectory: true)
            }
            try files.createDirectory(at: destination, withIntermediateDirectories: false)
            var copied = Set<String>()
            let tracks = [take.screenFile, take.cameraFile, take.microphoneFile, take.systemAudioFile]
            for path in tracks.compactMap({ $0 }) where copied.insert(path).inserted {
                let source = try ProjectPackage.mediaURL(path, in: project)
                guard try source.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                var target = destination.appendingPathComponent(source.lastPathComponent)
                var index = 1
                while files.fileExists(atPath: target.path) {
                    index += 1
                    target = destination.appendingPathComponent("\(index)-\(source.lastPathComponent)")
                }
                try files.copyItem(at: source, to: target)
            }
        }
    }
}
