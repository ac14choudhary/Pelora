import CoreGraphics
import Foundation
import PeloraCore
import Vision

enum VisionRedactor {
    /// A mask covers the whole recognized line. Only categories leave this function.
    static func regions(in image: CGImage, phrases: [String] = [], fast: Bool = false) throws -> [DetectedRegion] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = fast ? .fast : .accurate
        request.customWords = phrases
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let hits = RedactionScanner.scan(text, phrases: phrases)
            guard !hits.isEmpty else { return nil }
            let box = observation.boundingBox
            // Vision uses a bottom-left origin. Capture space uses a top-left origin.
            let rect = Rect2(
                x: box.origin.x,
                y: 1 - box.origin.y - box.height,
                width: box.width,
                height: box.height
            )
            let categories = Set(hits.map(\.kind.rawValue)).sorted()
            return DetectedRegion(rect: rect, label: categories.joined(separator: ", "))
        }
    }
}
