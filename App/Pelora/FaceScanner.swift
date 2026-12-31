import CoreGraphics
import Foundation
import PeloraCore
import Vision

enum FaceScanner {
    static func regions(in image: CGImage, label: String) throws -> [DetectedRegion] {
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try handler.perform([request])
        return (request.results ?? []).map { observation in
            let box = observation.boundingBox
            return DetectedRegion(
                rect: Rect2(x: box.origin.x, y: 1 - box.origin.y - box.height,
                            width: box.width, height: box.height),
                label: label
            )
        }
    }
}
