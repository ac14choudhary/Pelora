import CoreGraphics
import Foundation
import PeloraCore
import Vision

enum VisionRedactor {
    /// Samples a frame, reads text on device, and returns masks for sensitive strings.
    static func masks(in image: CGImage, takeID: UUID, sourceTime: Double) -> [MaskRegion] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([request])
        let observations = request.results ?? []
        var masks: [MaskRegion] = []
        for observation in observations {
            guard let text = observation.topCandidates(1).first?.string else { continue }
            let hits = RedactionScanner.scan(text)
            guard !hits.isEmpty else { continue }
            let box = observation.boundingBox
            // Vision uses a bottom-left origin. Capture space uses a top-left origin.
            let rect = Rect2(
                x: box.origin.x,
                y: 1 - box.origin.y - box.height,
                width: box.width,
                height: box.height
            )
            masks.append(
                MaskRegion(
                    takeID: takeID,
                    sourceStart: max(0, sourceTime - 0.4),
                    sourceEnd: sourceTime + 1.2,
                    rect: rect,
                    label: hits.map(\.kind.rawValue).joined(separator: ", "),
                    blur: true
                )
            )
        }
        return masks
    }
}
