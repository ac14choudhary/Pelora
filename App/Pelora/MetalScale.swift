import CoreImage
import CoreVideo
import Foundation
import Metal

/// Scales a full-resolution crop with a Metal-backed Core Image context so zooms stay sharp.
enum MetalScale {
    private static let device = MTLCreateSystemDefaultDevice()
    private static let context: CIContext = {
        if let device {
            return CIContext(mtlDevice: device, options: [.cacheIntermediates: false])
        }
        return CIContext(options: [.useSoftwareRenderer: false])
    }()

    static func lanczos(_ image: CGImage, width: Int, height: Int, source: CGRect? = nil) -> CGImage? {
        guard width > 1, height > 1 else { return image }
        let input = CIImage(cgImage: image)
        // Keep the subpixel viewport through sampling. The screen track uses a
        // top-left origin while Core Image measures from the lower left.
        let crop = source ?? input.extent
        let scaleX = CGFloat(width) / max(crop.width, 1)
        let scaleY = CGFloat(height) / max(crop.height, 1)
        let scaled = input.applyingFilter("CILanczosScaleTransform", parameters: [
            kCIInputScaleKey: scaleY,
            kCIInputAspectRatioKey: scaleX / max(scaleY, 0.0001)
        ])
        let shifted = scaled.transformed(by: CGAffineTransform(translationX: -crop.minX * scaleX, y: -(input.extent.height - crop.maxY) * scaleY))
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        return context.createCGImage(shifted, from: rect)
    }

    /// Sample the visible rectangle directly from the decoder surface. Converting
    /// the whole Retina frame to an RGB bitmap before scaling stalls the editor.
    static func playback(_ buffer: CVPixelBuffer, source: CGRect, size: CGSize) -> CGImage? {
        let input = CIImage(cvPixelBuffer: buffer)
        let width = max(size.width.rounded(), 2)
        let height = max(size.height.rounded(), 2)
        let sx = width / max(source.width, 1)
        let sy = height / max(source.height, 1)
        let transform = CGAffineTransform(a: sx, b: 0, c: 0, d: sy,
                                          tx: -source.minX * sx, ty: -(input.extent.height - source.maxY) * sy)
        let output = input.transformed(by: transform, highQualityDownsample: true)
        return context.createCGImage(output, from: CGRect(x: 0, y: 0, width: width, height: height))
    }

    static func blurred(_ image: CGImage, radius: Double) -> CGImage? {
        let input = CIImage(cgImage: image)
        let output = input
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
            .cropped(to: input.extent)
        return context.createCGImage(output, from: input.extent)
    }
}
