import CoreGraphics
import Foundation
import PeloraCore
import Vision

enum FaceScanner {
    static func masks(in image: CGImage, takeID: UUID, sourceTime: Double) -> [MaskRegion] {
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([request])
        return (request.results ?? []).map { observation in
            let box = observation.boundingBox
            return MaskRegion(
                takeID: takeID,
                sourceStart: max(0, sourceTime - 0.35),
                sourceEnd: sourceTime + 0.45,
                rect: Rect2(
                    x: box.origin.x,
                    y: 1 - box.origin.y - box.height,
                    width: box.width,
                    height: box.height
                ),
                label: "face",
                blur: true
            )
        }
    }
}
