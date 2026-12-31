import CoreImage
import CoreVideo
import Foundation
import Metal

/// Scales a full-resolution crop with a Metal-backed Core Image context so zooms stay sharp.
enum MetalScale {
    private static let device = MTLCreateSystemDefaultDevice()
    private static func makeContext(screen: Bool) -> CIContext {
        var options: [CIContextOption: Any] = [.cacheIntermediates: false]
        if screen, let space = CGColorSpace(name: CGColorSpace.extendedSRGB) {
            // A thin dark glyph on a white UI loses most of its weight if we
            // average linear-light pixels. Keep profile conversion enabled.
            options[.workingColorSpace] = space
        }
        if let device { return CIContext(mtlDevice: device, options: options) }
        return CIContext(options: options)
    }

    private static let screenContext = makeContext(screen: true)
    private static let blurContext = makeContext(screen: false)

    static func lanczos(_ image: CGImage, width: Int, height: Int, source: CGRect? = nil) -> CGImage? {
        guard width > 1, height > 1 else { return image }
        let full = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let crop = source ?? full
        if crop.size == CGSize(width: width, height: height), crop == crop.integral, full.contains(crop) {
            return crop == full ? image : image.cropping(to: crop)
        }
        return sample(CIImage(cgImage: image), source: crop, width: width, height: height)
    }

    /// Keep the decoder's surface in its native format up to the final sample.
    static func playback(_ buffer: CVPixelBuffer, source: CGRect, size: CGSize) -> CGImage? {
        sample(CIImage(cvPixelBuffer: buffer), source: source,
               width: max(2, Int(size.width.rounded())), height: max(2, Int(size.height.rounded())))
    }

    private static func sample(_ input: CIImage, source: CGRect, width: Int, height: Int) -> CGImage? {
        guard !source.isEmpty else { return nil }
        let output = CGRect(x: 0, y: 0, width: width, height: height)
        // Screen coordinates start at the top left. Translate the fractional
        // viewport before reduction so moving zooms never shift a smaller bitmap.
        // The lazy crop also keeps the filter from sampling past a trimmed edge.
        let translation = CGAffineTransform(translationX: -source.minX, y: source.maxY - input.extent.height)
        let viewport = input.transformed(by: translation)
            .cropped(to: CGRect(origin: .zero, size: source.size))
        if source.size == output.size {
            return screenContext.createCGImage(viewport, from: output)
        }
        let sx = output.width / source.width
        let sy = output.height / source.height
        let scaled = viewport.clampedToExtent().applyingFilter("CILanczosScaleTransform", parameters: [
            kCIInputScaleKey: sy, kCIInputAspectRatioKey: sx / sy
        ])
        return screenContext.createCGImage(scaled, from: output)
    }

    static func blurred(_ image: CGImage, radius: Double) -> CGImage? {
        let input = CIImage(cgImage: image)
        let output = input
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
            .cropped(to: input.extent)
        return blurContext.createCGImage(output, from: input.extent)
    }
}
