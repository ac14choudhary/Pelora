import AppKit
import CoreImage
import CoreVideo
import Foundation
import PeloraCore

enum FrameComposer {
    static func render(
        screen: CGImage,
        camera: CGImage?,
        document: ProjectDocument,
        outputTime: Double,
        canvas: CGSize,
        backgroundImage: CGImage? = nil
    ) -> CGImage? {
        let width = Int(canvas.width)
        let height = Int(canvas.height)
        guard width > 1, height > 1 else { return nil }
        guard let moment = document.timeline.locate(outputTime: outputTime),
              let take = document.take(id: moment.clip.takeID) else { return nil }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        drawBackground(document.style.background, image: backgroundImage, in: context, size: canvas)

        let pad = document.style.padding * min(canvas.width, canvas.height)
        let inset = document.style.inset * min(canvas.width, canvas.height)
        let content = CGRect(
            x: pad + inset,
            y: pad + inset,
            width: max(canvas.width - (pad + inset) * 2, 2),
            height: max(canvas.height - (pad + inset) * 2, 2)
        )
        let radius = document.style.cornerRadius * min(content.width, content.height)

        if document.style.shadow > 0.01 {
            context.saveGState()
            context.setShadow(
                offset: CGSize(width: 0, height: -10),
                blur: 28 * document.style.shadow,
                color: NSColor.black.withAlphaComponent(0.28 * document.style.shadow).cgColor
            )
            context.setFillColor(NSColor.black.cgColor)
            context.addPath(CGPath(roundedRect: content, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.fillPath()
            context.restoreGState()
        }

        let zooms = document.zooms.filter { $0.takeID == take.id }
        let pose = ZoomEngine.pose(
            at: moment.sourceTime,
            track: take.cursor,
            segments: zooms,
            settings: document.zoomSettings
        )
        let visible = ZoomEngine.visibleRect(for: pose)

        context.saveGState()
        context.addPath(CGPath(roundedRect: content, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.clip()
        // CGImage cropping uses a top-left origin, matching capture-space zoom rects.
        let source = CGRect(
            x: visible.x * CGFloat(screen.width),
            y: visible.y * CGFloat(screen.height),
            width: visible.width * CGFloat(screen.width),
            height: visible.height * CGFloat(screen.height)
        )
        if let cropped = screen.cropping(to: source.integral) {
            context.draw(cropped, in: content)
        } else {
            context.draw(screen, in: content)
        }

        if !moment.clip.hideCursor {
            drawCursor(
                take: take,
                sourceTime: moment.sourceTime,
                style: document.cursorStyle,
                visible: visible,
                content: content,
                context: context
            )
        }

        for mask in document.masks where mask.takeID == take.id && mask.contains(sourceTime: moment.sourceTime) {
            let rect = map(mask.rect, visible: visible, into: content)
            context.setFillColor(NSColor(calibratedWhite: 0.12, alpha: 0.82).cgColor)
            context.fill(rect)
        }
        context.restoreGState()

        let webcam = document.webcamLayout(atOutputTime: outputTime)
        if webcam.visible, let camera {
            drawCamera(camera, layout: webcam, zoomed: pose.scale > 1.05, canvas: canvas, context: context)
        }

        if document.style.showShortcuts {
            drawShortcut(take: take, sourceTime: moment.sourceTime, canvas: canvas, context: context)
        }
        if document.style.showCaptions, let cue = CaptionEditor.cue(at: moment.sourceTime, takeID: take.id, cues: document.captions) {
            drawCaption(cue.text, canvas: canvas, context: context)
        }

        return context.makeImage()
    }

    private static func drawBackground(_ style: BackgroundStyle, image backgroundImage: CGImage?, in context: CGContext, size: CGSize) {
        switch style.kind {
        case .solid:
            context.setFillColor(style.solid.cgColor)
            context.fill(CGRect(origin: .zero, size: size))
        case .gradient:
            let colors = [style.gradientStart.cgColor, style.gradientEnd.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                context.drawLinearGradient(
                    gradient,
                    start: .zero,
                    end: CGPoint(x: size.width, y: size.height),
                    options: []
                )
            }
        case .image:
            if let backgroundImage {
                context.draw(backgroundImage, in: CGRect(origin: .zero, size: size))
                return
            }
            fallthrough
        case .generated:
            let pixels = WallpaperLibrary.render(id: style.generatedID, width: Int(size.width), height: Int(size.height))
            if let image = image(from: pixels, width: Int(size.width), height: Int(size.height)) {
                context.draw(image, in: CGRect(origin: .zero, size: size))
            }
        }
    }

    private static func drawCursor(
        take: Take,
        sourceTime: Double,
        style: CursorStyle,
        visible: Rect2,
        content: CGRect,
        context: CGContext
    ) {
        let rendered = CursorSmoother.render(track: take.cursor, style: style, at: sourceTime)
        guard rendered.opacity > 0.02 else { return }
        let point = map(rendered.position, visible: visible, into: content)
        let size = 18 * style.size

        if style.motionBlur {
            let speed = rendered.velocity.length
            if speed > 0.35 {
                for step in 1...3 {
                    let trail = Vec2(
                        x: rendered.position.x - rendered.velocity.x * 0.012 * Double(step),
                        y: rendered.position.y - rendered.velocity.y * 0.012 * Double(step)
                    )
                    let trailPoint = map(trail, visible: visible, into: content)
                    drawArrow(at: trailPoint, size: size, opacity: rendered.opacity * 0.18, context: context)
                }
            }
        }

        if style.clickHighlight, rendered.clickPulse > 0 {
            let radius = size * (0.8 + (1 - rendered.clickPulse) * 1.4)
            context.setStrokeColor(NSColor(calibratedRed: 0.77, green: 0.42, blue: 0.23, alpha: rendered.clickPulse).cgColor)
            context.setLineWidth(2)
            context.strokeEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        }

        drawArrow(at: point, size: size, opacity: rendered.opacity, context: context)
    }

    private static func drawArrow(at point: CGPoint, size: CGFloat, opacity: Double, context: CGContext) {
        context.saveGState()
        context.setAlpha(opacity)
        context.translateBy(x: point.x, y: point.y)
        context.scaleBy(x: 1, y: -1)
        let path = CGMutablePath()
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: 0, y: size))
        path.addLine(to: CGPoint(x: size * 0.28, y: size * 0.72))
        path.addLine(to: CGPoint(x: size * 0.62, y: size * 0.72))
        path.closeSubpath()
        context.setFillColor(NSColor.white.cgColor)
        context.setStrokeColor(NSColor.black.withAlphaComponent(0.7).cgColor)
        context.setLineWidth(1.2)
        context.addPath(path)
        context.drawPath(using: .fillStroke)
        context.restoreGState()
    }

    private static func drawCamera(
        _ image: CGImage,
        layout: WebcamLayout,
        zoomed: Bool,
        canvas: CGSize,
        context: CGContext
    ) {
        let scale = layout.shrinkWhileZoomed && zoomed ? 0.72 : 1
        let side = min(canvas.width, canvas.height) * layout.size * scale
        let margin = 24.0
        let origin: CGPoint
        switch layout.corner {
        case .topLeft: origin = CGPoint(x: margin, y: canvas.height - margin - side)
        case .topRight: origin = CGPoint(x: canvas.width - margin - side, y: canvas.height - margin - side)
        case .bottomLeft: origin = CGPoint(x: margin, y: margin)
        case .bottomRight: origin = CGPoint(x: canvas.width - margin - side, y: margin)
        }
        let rect = CGRect(origin: origin, size: CGSize(width: side, height: side))
        context.saveGState()
        switch layout.shape {
        case .circle:
            context.addEllipse(in: rect)
        case .rounded:
            context.addPath(CGPath(roundedRect: rect, cornerWidth: side * 0.18, cornerHeight: side * 0.18, transform: nil))
        case .square:
            context.addRect(rect)
        }
        context.clip()
        if layout.mirrored {
            context.translateBy(x: rect.midX, y: rect.midY)
            context.scaleBy(x: -1, y: 1)
            context.translateBy(x: -rect.midX, y: -rect.midY)
        }
        context.draw(image, in: rect)
        context.restoreGState()
    }

    private static func drawShortcut(take: Take, sourceTime: Double, canvas: CGSize, context: CGContext) {
        guard let key = take.cursor.keys.last(where: { $0.isShortcut && sourceTime - $0.time >= 0 && sourceTime - $0.time < 1.1 }),
              let label = key.label else { return }
        let text = label as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 18, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let textSize = text.size(withAttributes: attributes)
        let rect = CGRect(
            x: (canvas.width - textSize.width) / 2 - 14,
            y: 28,
            width: textSize.width + 28,
            height: textSize.height + 12
        )
        context.setFillColor(NSColor.black.withAlphaComponent(0.72).cgColor)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil))
        context.fillPath()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        text.draw(at: CGPoint(x: rect.minX + 14, y: rect.minY + 6), withAttributes: attributes)
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func drawCaption(_ text: String, canvas: CGSize, context: CGContext) {
        let shown = RedactionScanner.redacted(text) as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 22, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let textSize = shown.size(withAttributes: attributes)
        let rect = CGRect(
            x: (canvas.width - textSize.width) / 2 - 16,
            y: 72,
            width: textSize.width + 32,
            height: textSize.height + 14
        )
        context.setFillColor(NSColor.black.withAlphaComponent(0.62).cgColor)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: 8, cornerHeight: 8, transform: nil))
        context.fillPath()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        shown.draw(at: CGPoint(x: rect.minX + 16, y: rect.minY + 7), withAttributes: attributes)
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func map(_ point: Vec2, visible: Rect2, into content: CGRect) -> CGPoint {
        let x = (point.x - visible.x) / max(visible.width, 0.0001)
        let y = (point.y - visible.y) / max(visible.height, 0.0001)
        return CGPoint(
            x: content.minX + x * content.width,
            y: content.maxY - y * content.height
        )
    }

    private static func map(_ rect: Rect2, visible: Rect2, into content: CGRect) -> CGRect {
        let topLeft = map(Vec2(x: rect.x, y: rect.y), visible: visible, into: content)
        let bottomRight = map(Vec2(x: rect.maxX, y: rect.maxY), visible: visible, into: content)
        return CGRect(
            x: min(topLeft.x, bottomRight.x),
            y: min(topLeft.y, bottomRight.y),
            width: abs(bottomRight.x - topLeft.x),
            height: abs(bottomRight.y - topLeft.y)
        )
    }

    private static func image(from pixels: [UInt8], width: Int, height: Int) -> CGImage? {
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }
}

private extension RGBAColor {
    var cgColor: CGColor {
        CGColor(red: r, green: g, blue: b, alpha: a)
    }
}
