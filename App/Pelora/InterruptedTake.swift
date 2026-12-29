import Foundation

enum InterruptedTake {
    static let markerName = "in-progress.json"

    static func unfinishedMovie(in film: URL) -> URL? {
        let takes = film.appendingPathComponent("takes", isDirectory: true)
        guard let folders = try? FileManager.default.contentsOfDirectory(at: takes, includingPropertiesForKeys: nil) else {
            return nil
        }
        for folder in folders {
            let marker = folder.appendingPathComponent(markerName)
            let movie = folder.appendingPathComponent("screen.mov")
            if FileManager.default.fileExists(atPath: marker.path),
               FileManager.default.fileExists(atPath: movie.path) {
                return movie
            }
        }
        return nil
    }
}
