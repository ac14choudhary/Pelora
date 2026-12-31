import AppKit
import CoreImage
import CoreVideo
import Foundation
import PeloraCore
import Vision

enum FrameComposer {
    private static let contextGPU = CIContext(options: [.useSoftwareRenderer: false, .cacheIntermediates: false])

    // NSCache is thread-safe. The keys only identify generated artwork, never user frames.
    private final class WallpaperCache: @unchecked Sendable {
        private let images = NSCache<NSString, CGImage>()

        init() {
            images.totalCostLimit = 64 * 1024 * 1024
            images.countLimit = 18
        }

        func get(id: String, width: Int, height: Int) -> CGImage? {
            let key = "\(width)x\(height)-\(id)" as NSString
            if let hit = images.object(forKey: key) { return hit }
            let pixels = WallpaperLibrary.render(id: id, width: width, height: height)
            guard let result = FrameComposer.image(from: pixels, width: width, height: height) else { return nil }
            images.setObject(result, forKey: key, cost: result.bytesPerRow * height)
            return result
        }
    }

    private static let wallpapers = WallpaperCache()

    static func wallpaperThumbnail(id: String) -> CGImage? {
        wallpapers.get(id: id, width: 168, height: 96)
    }

    enum Screen {
        case image(CGImage)
        case playback(CVPixelBuffer)
    }

    static func referenceCanvas(for document: ProjectDocument) -> CGSize {
        let size = document.export.canvas(aspect: document.style.aspect)
        let canvas = CGSize(width: size.width, height: size.height)
        return document.export.format == .gif ? document.export.gifSize(for: canvas) : canvas
    }

    static func backgroundBlurRadius(document: ProjectDocument, canvas: CGSize) -> CGFloat {
        let blur = document.resolvedFinish.backgroundBlur
        return blur > 0.02 ? (2 + blur * 18) * canvas.width / referenceCanvas(for: document).width : 0
    }

    static func render(
        screen: Screen,
        motionPreview: MotionPreview? = nil,
        camera: CGImage?,
        document: ProjectDocument,
        outputTime: Double,
        canvas outputSize: CGSize,
        referenceCanvas: CGSize? = nil,
        backgroundImage: CGImage? = nil
    ) -> CGImage? {
        let canvas = referenceCanvas ?? outputSize
        let width = Int(outputSize.width)
        let height = Int(outputSize.height)
        guard width > 1, height > 1 else { return nil }
        guard let moment = document.timeline.locate(outputTime: outputTime),
              let take = document.take(id: moment.clip.takeID) else { return nil }

        let camera = document.showsCamera(for: take, atOutputTime: outputTime) ? camera : nil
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
        context.interpolationQuality = .high

        // Lay out text, cursor, effects and camera in export coordinates.
        // Only the preview's bitmap resolution changes between pause and play.
        let sx = outputSize.width / canvas.width
        let sy = outputSize.height / canvas.height
        func aligned(_ value: CGFloat, _ scale: CGFloat) -> CGFloat {
            (value * scale).rounded() / scale
        }

        let finish = document.resolvedFinish
        let crop = CropMath.clamped(finish.crop)
        let picture: CGImage?
        let frame: CGRect
        switch screen {
        case .playback(let buffer):
            picture = nil
            frame = cropRect(crop, width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        case .image(let image):
            let rect = cropRect(crop, width: image.width, height: image.height)
            let cropped = crop == .unit ? image : (image.cropping(to: rect) ?? image)
            picture = cropped
            frame = CGRect(x: 0, y: 0, width: cropped.width, height: cropped.height)
        }
        guard !frame.isEmpty else { return nil }
        let pad = (document.style.padding + document.style.inset) * min(canvas.width, canvas.height)
        let bounds = CGRect(origin: .zero, size: canvas).insetBy(dx: pad, dy: pad)
        let fit = min(bounds.width / frame.width, bounds.height / frame.height)
        let fitWidth = frame.width * fit
        let fitHeight = frame.height * fit
        let stage = document.cameraStage(atOutputTime: outputTime)
        // Align the destination once. A fractional draw would resample even a
        // perfectly scaled screen and soften fine rules, text and code. Keep
        // the source and zoom fractional, and map all overlays to this same box.
        let cameraFillsBounds = camera != nil && (stage == .full || stage == .split)
        let contentWidth = aligned(cameraFillsBounds ? bounds.width : fitWidth, sx)
        let contentHeight = aligned(cameraFillsBounds ? bounds.height : fitHeight, sy)
        let content = CGRect(x: aligned(bounds.midX - contentWidth / 2, sx),
                             y: aligned(bounds.midY - contentHeight / 2, sy),
                             width: contentWidth, height: contentHeight)
        let radius = document.style.cornerRadius * min(content.width, content.height)

        let track = CropMath.remap(take.cursor, crop: crop)
        var zoomSettings = document.zoomSettings
        if finish.instantZoom { zoomSettings.instant = true }
        let zooms = document.zooms.compactMap { segment -> ZoomSegment? in
            guard segment.takeID == take.id, segment.contains(moment.sourceTime) else { return nil }
            var zoom = segment
            if zoom.generated {
                zoom.sourceStart = max(0, zoom.sourceStart)
                zoom.sourceEnd = min(take.duration, zoom.sourceEnd)
            }
            zoom.pinnedPoint = CropMath.remap(zoom.pinnedPoint, crop: crop)
            return zoom
        }
        let pose = ZoomEngine.pose(
            at: moment.sourceTime,
            track: track,
            segments: zooms,
            settings: zoomSettings
        )
        let visible = ZoomEngine.visibleRect(for: pose)
        let axis = document.splitAxis(atOutputTime: outputTime)
        let preparedCamera = camera.map { prepared($0, finish: finish) }
        let showsScreen = stage != .full || preparedCamera == nil
        let screenContent: CGRect
        if stage == .split, preparedCamera != nil, axis == .stacked {
            screenContent = content.divided(atDistance: aligned(content.height * 0.40, sy), from: .minYEdge).remainder
        } else if stage == .split, preparedCamera != nil {
            screenContent = content.divided(atDistance: aligned(content.width * 0.58, sx), from: .minXEdge).slice
        } else {
            screenContent = content
        }

        let source = CGRect(
            x: frame.minX + visible.x * frame.width,
            y: frame.minY + visible.y * frame.height,
            width: visible.width * frame.width,
            height: visible.height * frame.height
        )
        // The motion pass runs in parallel with decoding and resampling the screen.
        var playbackImage: CGImage?
        if showsScreen, case .playback(let buffer) = screen {
            let size = CGSize(width: screenContent.width * sx, height: screenContent.height * sy)
            playbackImage = MetalScale.playback(buffer, source: source, size: size)
            guard playbackImage != nil else { return nil }
        }
        if finish.transparentBackdrop && document.export.format == .prores && document.export.proresProfile.keepsAlpha {
            context.clear(CGRect(origin: .zero, size: outputSize))
        } else if let motionPreview, let image = motionPreview.frame() {
            context.draw(image, in: CGRect(origin: .zero, size: outputSize))
        } else {
            let blur = finish.backgroundBlur > 0.02 ? (2 + finish.backgroundBlur * 18) * sx : 0
            drawBackground(document.style.background, time: outputTime, image: backgroundImage, blur: blur, in: context, size: outputSize)
        }
        context.scaleBy(x: sx, y: sy)

        if document.style.shadow > 0.01 {
            let radians = finish.shadowAngle * .pi / 180
            // Quartz specifies shadow offset and blur in device pixels.
            let distance = finish.shadowDistance * document.style.shadow * sx
            context.saveGState()
            context.setShadow(
                offset: CGSize(width: cos(radians) * distance, height: -sin(radians) * distance),
                blur: (16 + 28 * finish.shadowSoftness) * document.style.shadow * sx,
                color: NSColor.black.withAlphaComponent(0.28 * document.style.shadow).cgColor
            )
            context.setFillColor(NSColor.black.cgColor)
            context.addPath(CGPath(roundedRect: content, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.fillPath()
            context.restoreGState()
        }

        if finish.deviceFrame {
            context.saveGState()
            context.setStrokeColor(NSColor(calibratedWhite: 0.12, alpha: 0.92).cgColor)
            context.setLineWidth(max(6, min(content.width, content.height) * 0.018))
            context.addPath(CGPath(roundedRect: content.insetBy(dx: -5, dy: -5), cornerWidth: radius + 6, cornerHeight: radius + 6, transform: nil))
            context.strokePath()
            context.restoreGState()
        }

        if showsScreen {
            context.saveGState()
            context.addPath(CGPath(roundedRect: screenContent, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.clip()
            let hold = finish.freezeCursorAtEnd && moment.clipIndex == document.timeline.clips.count - 1
                ? CursorSmoother.freezeTime(for: moment.clip) : nil
            let pointerTime = min(moment.sourceTime, hold ?? .infinity)
            // The magnifier samples the original frame. Keep it out of masked
            // moments so it cannot duplicate private text outside its cover.
            let useGlass = finish.focusGlass && track.hasPointerTrack &&
                track.sample(at: pointerTime).outsideCapture != true &&
                !document.masks.contains(where: {
                    $0.takeID == take.id && $0.highlight != true && $0.contains(sourceTime: moment.sourceTime)
                })
            if let playbackImage {
                context.draw(playbackImage, in: screenContent)
            } else if useGlass, let picture {
                drawSharp(picture, in: screenContent, context: context)
                let pointer = CropMath.remap(track.sample(at: pointerTime).position, crop: .unit)
                drawFocusGlass(
                    picture: picture,
                    pointer: pointer,
                    content: screenContent,
                    size: finish.loupeSize,
                    strength: finish.loupeStrength,
                    context: context
                )
            } else if let picture {
                drawSharp(picture, source: source, in: screenContent, context: context)
            }

            let smooth = finish.smoothingEnabled(for: moment.clip.id)
            if track.hasPointerTrack, !moment.clip.hideCursor, !document.cursorStyle.hidden {
                var style = document.cursorStyle
                if !smooth { style.smoothing = 0 }
                let rendered = CursorSmoother.render(
                    track: track, style: style, at: moment.sourceTime, freezeAfter: hold
                )
                if finish.cursorSpotlight {
                    context.restoreGState()
                    drawCursorSpotlight(
                        rendered: rendered,
                        finish: finish,
                        visible: useGlass ? .unit : visible,
                        content: screenContent,
                        canvas: CGRect(origin: .zero, size: canvas),
                        context: context
                    )
                    context.saveGState()
                    context.addPath(CGPath(roundedRect: screenContent, cornerWidth: radius, cornerHeight: radius, transform: nil))
                    context.clip()
                }
                drawCursor(
                    rendered: rendered,
                    track: track,
                    sourceTime: pointerTime,
                    outputTime: outputTime,
                    duration: document.timeline.outputDuration,
                    style: style,
                    finish: finish,
                    visible: useGlass ? .unit : visible,
                    content: screenContent,
                    context: context
                )
            }

            for mask in document.masks where mask.takeID == take.id && mask.contains(sourceTime: moment.sourceTime) {
                if mask.label == "face-camera" { continue }
                if mask.label == "face", !finish.faceBlurTakes.contains(take.id) { continue }
                if mask.blur == true, mask.label != "face", mask.label != "manual", !finish.hideSensitive { continue }
                let mapped = CropMath.remap(Vec2(x: mask.rect.x, y: mask.rect.y), crop: crop)
                let mappedEnd = CropMath.remap(Vec2(x: mask.rect.maxX, y: mask.rect.maxY), crop: crop)
                let rect = map(
                    Rect2(x: mapped.x, y: mapped.y, width: mappedEnd.x - mapped.x, height: mappedEnd.y - mapped.y),
                    visible: useGlass ? .unit : visible,
                    into: screenContent
                )
                if mask.highlight == true {
                    context.saveGState()
                    context.setFillColor(NSColor.black.withAlphaComponent(0.42).cgColor)
                    context.addRect(screenContent)
                    context.addRect(rect)
                    context.fillPath(using: .evenOdd)
                    context.restoreGState()
                } else if mask.blur == true {
                    blurRegion(rect, canvas: canvas, context: context)
                } else {
                    context.setFillColor(NSColor(calibratedWhite: 0.12, alpha: 0.82).cgColor)
                    context.fill(rect)
                }
            }

            drawAnnotations(
                finish.annotations.filter { $0.takeID == take.id && $0.contains(sourceTime: moment.sourceTime) },
                crop: crop,
                visible: useGlass ? .unit : visible,
                content: screenContent,
                context: context
            )
            context.restoreGState()
        }

        let webcam = document.webcamLayout(atOutputTime: outputTime)
        if let preparedCamera, stage == .full {
            context.saveGState()
            context.addPath(CGPath(roundedRect: content, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.clip()
            if webcam.mirrored {
                context.translateBy(x: content.midX, y: content.midY)
                context.scaleBy(x: -1, y: 1)
                context.translateBy(x: -content.midX, y: -content.midY)
            }
            context.draw(preparedCamera, in: cameraImageRect(preparedCamera, filling: content))
            context.restoreGState()
            drawCameraFaces(
                image: preparedCamera,
                document: document,
                take: take,
                sourceTime: moment.sourceTime,
                cameraRect: content,
                mirrored: webcam.mirrored,
                context: context,
                canvas: canvas
            )
        } else if let preparedCamera, stage == .split {
            let cameraRect: CGRect
            if axis == .stacked {
                cameraRect = CGRect(x: content.minX, y: content.minY, width: content.width, height: screenContent.minY - content.minY)
            } else {
                cameraRect = content.divided(atDistance: aligned(content.width * 0.40, sx), from: .maxXEdge).slice
            }
            context.saveGState()
            context.addPath(CGPath(roundedRect: cameraRect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.clip()
            context.draw(preparedCamera, in: cameraImageRect(preparedCamera, filling: cameraRect))
            context.restoreGState()
            drawCameraFaces(
                image: preparedCamera,
                document: document,
                take: take,
                sourceTime: moment.sourceTime,
                cameraRect: cameraRect,
                mirrored: false,
                context: context,
                canvas: canvas
            )
        } else if let preparedCamera, stage == .overlay {
            drawCamera(preparedCamera, layout: webcam, zoomed: pose.scale > 1.05, canvas: canvas, context: context)
            if let cameraRect = cameraOverlayRect(layout: webcam, zoomed: pose.scale > 1.05, canvas: canvas) {
                drawCameraFaces(
                    image: preparedCamera,
                    document: document,
                    take: take,
                    sourceTime: moment.sourceTime,
                    cameraRect: cameraRect,
                    mirrored: webcam.mirrored,
                    context: context,
                    canvas: canvas
                )
            }
        }

        if document.style.showShortcuts {
            drawShortcut(take: take, sourceTime: moment.sourceTime, canvas: canvas, finish: finish, context: context)
        }
        if document.style.showCaptions, let cue = CaptionEditor.cue(at: moment.sourceTime, takeID: take.id, cues: document.captions) {
            drawCaption(cue.text, canvas: canvas, finish: finish, context: context)
        }

        return context.makeImage()
    }

    private static func drawBackground(_ style: BackgroundStyle, time: Double, image backgroundImage: CGImage?, blur: Double, in context: CGContext, size: CGSize) {
        switch style.kind {
        case .solid:
            context.setFillColor(style.solid.cgColor)
            context.fill(CGRect(origin: .zero, size: size))
        case .gradient:
            let colors = [style.gradientStart.cgColor, style.gradientEnd.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
        case .image, .generated, .motion:
            if style.kind == .image, let backgroundImage {
                let factor = max(size.width / CGFloat(backgroundImage.width), size.height / CGFloat(backgroundImage.height))
                let w = CGFloat(backgroundImage.width) * factor
                let h = CGFloat(backgroundImage.height) * factor
                context.draw(backgroundImage, in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
            } else if style.kind == .motion,
                      LabBackgroundRenderer.shared?.draw(style.motion ?? MotionBackground(), at: time, into: context) == true {
                // Metal wrote directly into the fresh RGBA context.
            } else if let image = wallpapers.get(id: style.generatedID, width: Int(size.width), height: Int(size.height)) {
                context.draw(image, in: CGRect(origin: .zero, size: size))
            }
        }
        if blur > 0, let drawn = context.makeImage(), let softened = blurred(drawn, radius: blur) {
            context.draw(softened, in: CGRect(origin: .zero, size: size))
        }
    }

    private static func drawFocusGlass(
        picture: CGImage,
        pointer: Vec2,
        content: CGRect,
        size: Double,
        strength: Double,
        context: CGContext
    ) {
        let magnification = CGFloat(LoupeMath.clampedStrength(strength))
        let sourceWidth = CGFloat(picture.width) / magnification
        let sourceHeight = CGFloat(picture.height) / magnification
        let source = CGRect(
            x: CGFloat(pointer.x) * CGFloat(picture.width) - sourceWidth / 2,
            y: CGFloat(pointer.y) * CGFloat(picture.height) - sourceHeight / 2,
            width: sourceWidth,
            height: sourceHeight
        ).integral
        guard let croppedFrame = picture.cropping(to: source) else { return }
        let side = min(content.width, content.height) * CGFloat(LoupeMath.clampedSize(size))
        let center = map(pointer, visible: .unit, into: content)
        let glass = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
        context.saveGState()
        context.addEllipse(in: glass)
        context.clip()
        drawSharp(croppedFrame, in: glass, context: context)
        context.restoreGState()
        context.setStrokeColor(NSColor.white.withAlphaComponent(0.9).cgColor)
        context.setLineWidth(3)
        context.strokeEllipse(in: glass.insetBy(dx: 1.5, dy: 1.5))
    }

    private static func drawSharp(_ image: CGImage, source: CGRect? = nil, in rect: CGRect, context: CGContext) {
        let pixels = context.convertToDeviceSpace(rect)
        let width = max(Int(pixels.width.rounded()), 2)
        let height = max(Int(pixels.height.rounded()), 2)
        if let scaled = MetalScale.lanczos(image, width: width, height: height, source: source) {
            context.draw(scaled, in: rect)
        } else if let source, let piece = image.cropping(to: source.integral) {
            context.draw(piece, in: rect)
        } else {
            context.draw(image, in: rect)
        }
    }

    private static func blurRegion(_ rect: CGRect, canvas: CGSize, context: CGContext) {
        let top = canvas.height - rect.maxY
        let crop = context.convertToDeviceSpace(CGRect(x: rect.minX, y: top, width: rect.width, height: rect.height)).integral
        guard crop.width > 2, crop.height > 2, let snapshot = context.makeImage(),
              let piece = snapshot.cropping(to: crop),
              let blurred = MetalScale.blurred(piece, radius: 12 * context.ctm.a) else {
            // A missed GPU render must never uncover a region marked for privacy.
            context.saveGState()
            context.setAlpha(1)
            context.setFillColor(NSColor.black.cgColor)
            context.fill(rect)
            context.restoreGState()
            return
        }
        context.draw(blurred, in: rect)
    }

    private static func drawCursor(
        rendered: RenderedCursor,
        track: CursorTrack,
        sourceTime: Double,
        outputTime: Double,
        duration: Double,
        style: CursorStyle,
        finish: FilmFinish,
        visible: Rect2,
        content: CGRect,
        context: CGContext
    ) {
        var rendered = rendered
        if finish.fadeCursorWhileTyping,
           track.keys.contains(where: { $0.isTyping && sourceTime - $0.time >= 0 && sourceTime - $0.time < 0.7 }) {
            rendered.opacity *= 0.15
        }
        if finish.loopCursor {
            let start = track.sample(at: 0).position
            rendered.position = CursorLoop.position(
                current: rendered.position,
                start: start,
                outputTime: outputTime,
                duration: duration
            )
        }
        if finish.hideCursorNearEnd, duration - outputTime < 0.45 {
            rendered.opacity *= max(0, (duration - outputTime) / 0.45)
        }
        guard rendered.opacity > 0.02 else { return }
        let point = map(rendered.position, visible: visible, into: content)
        let press = finish.cursorPress && rendered.clickPulse > 0 ? 1 - 0.16 * rendered.clickPulse : 1
        // Preserve a legible base on small exports and tightly cropped takes.
        // Apply the user's full size range after the minimum, including 50%.
        let size = max(10, 18 * max(content.width, content.height) / 1450) * style.size * press
        let tilt = finish.cursorTilt && style.smoothing > 0 ? min(max(rendered.velocity.x * 0.08, -0.12), 0.12) : 0
        let kind = finish.autoCursorKind ? track.sample(at: sourceTime).kind : nil

        if style.motionBlur {
            let speed = rendered.velocity.length
            let steps = max(finish.trailLength, 0)
            if speed > 0.35, steps > 0 {
                for step in 1...steps {
                    let trail = Vec2(
                        x: rendered.position.x - rendered.velocity.x * 0.003 * Double(step),
                        y: rendered.position.y - rendered.velocity.y * 0.003 * Double(step)
                    )
                    let trailPoint = map(trail, visible: visible, into: content)
                    drawGlyph(finish: finish, kind: kind, at: trailPoint, size: size, opacity: rendered.opacity * 0.16, tilt: tilt, context: context)
                }
            }
        }

        if style.clickHighlight, rendered.clickPulse > 0 {
            drawClickMark(finish: finish, at: point, size: size, pulse: rendered.clickPulse, context: context)
        }

        drawGlyph(finish: finish, kind: kind, at: point, size: size, opacity: rendered.opacity, tilt: tilt, context: context)
    }

    private static func drawCursorSpotlight(
        rendered: RenderedCursor,
        finish: FilmFinish,
        visible: Rect2,
        content: CGRect,
        canvas: CGRect,
        context: CGContext
    ) {
        guard rendered.opacity > 0.02 else { return }
        let point = map(rendered.position, visible: visible, into: content)
        let radius = min(content.width, content.height) * CGFloat(min(max(finish.spotlightRadius, 0.06), 0.4))
        context.saveGState()
        context.addRect(canvas)
        context.addEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        context.setFillColor(NSColor.black.withAlphaComponent(0.38).cgColor)
        context.fillPath(using: .evenOdd)
        context.restoreGState()
    }

    static func drawClickMark(finish: FilmFinish, at point: CGPoint, size: CGFloat, pulse: Double, context: CGContext) {
        let tint = NSColor(calibratedRed: finish.clickTint.r, green: finish.clickTint.g, blue: finish.clickTint.b, alpha: 1)
        if finish.clickMark == .spotlight {
            let radius = size * CGFloat(max(finish.clickScale, 0.4)) * (1.1 + (1 - pulse) * 0.8)
            context.setFillColor(tint.withAlphaComponent(0.28 * pulse).cgColor)
            context.fillEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
            return
        }
        let rings: Int
        switch finish.clickMark {
        case .ring: rings = 1
        case .ripple: rings = 2
        case .shockwave: rings = 3
        case .spotlight: rings = 0
        }
        for ring in 0..<rings {
            let spread = finish.clickMark == .ring ? 1.4 : 1.6 + Double(ring) * 0.75
            let radius = size * CGFloat(max(finish.clickScale, 0.4)) * (0.8 + (1 - pulse) * spread)
            let alpha = pulse * (ring == 0 ? 1 : 0.5)
            context.setStrokeColor(tint.withAlphaComponent(alpha).cgColor)
            context.setLineWidth(finish.clickMark == .shockwave ? 3 : 2)
            context.strokeEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        }
    }

    static func drawGlyph(
        finish: FilmFinish,
        kind: CursorKind?,
        at point: CGPoint,
        size: CGFloat,
        opacity: Double,
        tilt: Double,
        context: CGContext
    ) {
        context.saveGState()
        let shadowScale = abs(context.ctm.a)
        context.translateBy(x: point.x, y: point.y)
        context.rotate(by: CGFloat(tilt))
        context.translateBy(x: -point.x, y: -point.y)
        if finish.cursorShadow {
            context.setShadow(
                offset: CGSize(width: 0, height: -1.2 * shadowScale),
                blur: (2.4 + 4 * finish.cursorShadowStrength) * shadowScale,
                color: NSColor.black.withAlphaComponent(0.28 * finish.cursorShadowStrength).cgColor
            )
        }
        let fill = nsColor(finish.cursorFill)
        let outline = nsColor(finish.cursorOutline)
        let glyph = finish.cursorGlyph
        context.setShouldAntialias(true)
        context.interpolationQuality = .high
        if let kind, kind != .arrow {
            drawPath(CursorArt.path(for: kind), hotspot: CursorArt.hotspot(for: kind), at: point, size: size, fill: fill, outline: outline, paint: .filled, opacity: opacity, context: context)
        } else if glyph == .touch {
            context.setAlpha(opacity)
            let disc = CGRect(x: point.x - size * 0.46, y: point.y - size * 0.46,
                              width: size * 0.92, height: size * 0.92)
            context.setFillColor(fill.withAlphaComponent(0.34).cgColor)
            context.fillEllipse(in: disc)
            context.setLineWidth(max(0.8, size * 0.045))
            context.setStrokeColor(outline.cgColor)
            context.strokeEllipse(in: disc)
            context.setFillColor(fill.cgColor)
            context.fillEllipse(in: disc.insetBy(dx: size * 0.27, dy: size * 0.27))
        } else if glyph == .dot {
            context.setAlpha(opacity)
            let radius = size * 0.22
            context.setFillColor(fill.cgColor)
            context.fillEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
            context.setStrokeColor(outline.cgColor)
            context.setLineWidth(max(0.8, size * 0.05))
            context.strokeEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
        } else if glyph == .ring {
            context.setAlpha(opacity)
            let radius = size * 0.42
            context.setStrokeColor(outline.cgColor)
            context.setLineWidth(max(1, size * 0.08))
            context.strokeEllipse(in: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2))
            context.setFillColor(fill.cgColor)
            let dot = size * 0.10
            context.fillEllipse(in: CGRect(x: point.x - dot, y: point.y - dot, width: 2 * dot, height: 2 * dot))
        } else {
            let paint: CursorFill = (glyph == .outlineArrow) ? .outlined : (glyph == .filledArrow ? .filled : finish.cursorPaint)
            drawPath(CursorArt.path(for: glyph), hotspot: CursorArt.hotspot(for: glyph), at: point, size: size, fill: fill, outline: outline, paint: paint, opacity: opacity, context: context)
        }
        context.restoreGState()
    }

    private static func drawPath(
        _ ops: [CursorPathOp],
        hotspot: Vec2,
        at point: CGPoint,
        size: CGFloat,
        fill: NSColor,
        outline: NSColor,
        paint: CursorFill,
        opacity: Double,
        context: CGContext
    ) {
        guard !ops.isEmpty else { return }
        context.setAlpha(opacity)
        context.saveGState()
        context.translateBy(x: point.x, y: point.y)
        context.scaleBy(x: 1, y: -1)
        let path = CGMutablePath()
        func mapped(_ value: Vec2) -> CGPoint {
            CGPoint(x: (value.x - hotspot.x) * size, y: (value.y - hotspot.y) * size)
        }
        for op in ops {
            switch op {
            case .move(let value):
                path.move(to: mapped(value))
            case .line(let value):
                path.addLine(to: mapped(value))
            case .quad(let control, let end):
                path.addQuadCurve(to: mapped(end), control: mapped(control))
            case .close:
                path.closeSubpath()
            }
        }
        context.setFillColor(fill.cgColor)
        context.setStrokeColor(outline.cgColor)
        context.setLineWidth(paint == .outlined ? max(1.0, size * 0.07) : max(0.75, size * 0.045))
        context.setLineJoin(.round)
        context.setLineCap(.round)
        context.addPath(path)
        context.drawPath(using: paint == .outlined ? .stroke : .fillStroke)
        context.restoreGState()
    }

    private static func nsColor(_ color: RGBAColor) -> NSColor {
        NSColor(calibratedRed: color.r, green: color.g, blue: color.b, alpha: color.a)
    }

    private static func cropRect(_ crop: Rect2, width: Int, height: Int) -> CGRect {
        let w = Double(width), h = Double(height)
        return CGRect(x: crop.x * w, y: crop.y * h, width: crop.width * w, height: crop.height * h)
            .integral.intersection(CGRect(x: 0, y: 0, width: w, height: h))
    }

    private static func cameraOverlayRect(layout: WebcamLayout, zoomed: Bool, canvas: CGSize) -> CGRect? {
        let scale = layout.shrinkWhileZoomed && zoomed ? 0.72 : 1
        let side = min(canvas.width, canvas.height) * layout.size * scale
        guard side > 2 else { return nil }
        let margin = 24.0
        let origin: CGPoint
        switch layout.corner {
        case .topLeft: origin = CGPoint(x: margin, y: canvas.height - margin - side)
        case .topRight: origin = CGPoint(x: canvas.width - margin - side, y: canvas.height - margin - side)
        case .bottomLeft: origin = CGPoint(x: margin, y: margin)
        case .bottomRight: origin = CGPoint(x: canvas.width - margin - side, y: margin)
        }
        return CGRect(origin: origin, size: CGSize(width: side, height: side))
    }

    // Match the live preview's centered aspect fill. Keep the same image
    // rectangle for face masks so cropping a wide feed never shifts redaction.
    static func cameraImageRect(_ image: CGImage, filling frame: CGRect) -> CGRect {
        let scale = max(frame.width / CGFloat(image.width), frame.height / CGFloat(image.height))
        let width = CGFloat(image.width) * scale, height = CGFloat(image.height) * scale
        return CGRect(x: frame.midX - width / 2, y: frame.midY - height / 2, width: width, height: height)
    }

    private static func drawCameraFaces(
        image: CGImage,
        document: ProjectDocument,
        take: Take,
        sourceTime: Double,
        cameraRect: CGRect,
        mirrored: Bool,
        context: CGContext,
        canvas: CGSize
    ) {
        let finish = document.resolvedFinish
        guard finish.faceBlurTakes.contains(take.id) else { return }
        let picture = cameraImageRect(image, filling: cameraRect)
        for mask in document.masks where mask.takeID == take.id && mask.label == "face-camera" && mask.contains(sourceTime: sourceTime) {
            var face = mask.rect
            if mirrored {
                face.x = 1 - face.x - face.width
            }
            let rect = CGRect(
                x: picture.minX + face.x * picture.width,
                y: picture.maxY - (face.y + face.height) * picture.height,
                width: face.width * picture.width,
                height: face.height * picture.height
            ).intersection(cameraRect)
            guard !rect.isEmpty else { continue }
            blurRegion(rect, canvas: canvas, context: context)
        }
    }

    private static func drawCamera(
        _ image: CGImage,
        layout: WebcamLayout,
        zoomed: Bool,
        canvas: CGSize,
        context: CGContext
    ) {
        guard let rect = cameraOverlayRect(layout: layout, zoomed: zoomed, canvas: canvas) else { return }
        let side = rect.width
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
        context.draw(image, in: cameraImageRect(image, filling: rect))
        context.restoreGState()
    }

    private static func drawShortcut(take: Take, sourceTime: Double, canvas: CGSize, finish: FilmFinish, context: CGContext) {
        guard let key = take.cursor.keys.last(where: { $0.isShortcut && sourceTime - $0.time >= 0 && sourceTime - $0.time < 1.1 }),
              let label = key.label,
              !finish.hiddenShortcuts.contains(label) else { return }
        let fontSize = CGFloat(18 * max(finish.shortcutScale, 0.6))
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let tokens = finish.shortcutKeycaps ? keycaps(label) : [label]
        let sizes = tokens.map { ($0 as NSString).size(withAttributes: attributes) }
        let gap: CGFloat = 6
        let totalWidth = sizes.reduce(0) { $0 + $1.width + 18 } + gap * CGFloat(max(tokens.count - 1, 0))
        let height = (sizes.map(\.height).max() ?? fontSize) + 12
        let y = finish.shortcutAtTop ? canvas.height - height - 28 : 28
        var x = (canvas.width - totalWidth) / 2
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        for (token, size) in zip(tokens, sizes) {
            let rect = CGRect(x: x, y: y, width: size.width + 18, height: height)
            context.setFillColor(NSColor.black.withAlphaComponent(0.74).cgColor)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: 8, cornerHeight: 8, transform: nil))
            context.fillPath()
            (token as NSString).draw(at: CGPoint(x: rect.minX + 9, y: rect.minY + 6), withAttributes: attributes)
            x += rect.width + gap
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func keycaps(_ label: String) -> [String] {
        let marks = ["⌃", "⌥", "⇧", "⌘"]
        var tokens: [String] = []
        var rest = label
        for mark in marks where rest.contains(mark) {
            tokens.append(mark)
            rest = rest.replacingOccurrences(of: mark, with: "")
        }
        let tail = rest.trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty { tokens.append(tail) }
        return tokens.isEmpty ? [label] : tokens
    }

    private static func drawCaption(_ text: String, canvas: CGSize, finish: FilmFinish, context: CGContext) {
        let shown = RedactionScanner.redacted(text) as NSString
        let fontSize = 22 * max(finish.captionScale, 0.6)
        let color = NSColor(
            calibratedRed: finish.captionColor.r,
            green: finish.captionColor.g,
            blue: finish.captionColor.b,
            alpha: finish.captionColor.a
        )
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .semibold),
            .foregroundColor: color
        ]
        let textSize = shown.size(withAttributes: attributes)
        let y = finish.captionAtTop ? canvas.height - 72 - textSize.height : 72
        let rect = CGRect(
            x: (canvas.width - textSize.width) / 2 - 16,
            y: y,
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

    private static func drawAnnotations(
        _ annotations: [FilmAnnotation],
        crop: Rect2,
        visible: Rect2,
        content: CGRect,
        context: CGContext
    ) {
        for annotation in annotations {
            let start = map(CropMath.remap(annotation.start, crop: crop), visible: visible, into: content)
            let end = map(CropMath.remap(annotation.end, crop: crop), visible: visible, into: content)
            context.setStrokeColor(NSColor(calibratedRed: 0.77, green: 0.42, blue: 0.23, alpha: 0.95).cgColor)
            context.setFillColor(NSColor(calibratedRed: 0.77, green: 0.42, blue: 0.23, alpha: 0.95).cgColor)
            context.setLineWidth(3)
            context.move(to: start)
            context.addLine(to: end)
            context.strokePath()
            if annotation.kind == .arrow {
                let angle = atan2(end.y - start.y, end.x - start.x)
                let head: CGFloat = 12
                context.move(to: end)
                context.addLine(to: CGPoint(x: end.x - head * cos(angle - 0.4), y: end.y - head * sin(angle - 0.4)))
                context.move(to: end)
                context.addLine(to: CGPoint(x: end.x - head * cos(angle + 0.4), y: end.y - head * sin(angle + 0.4)))
                context.strokePath()
            }
            if !annotation.text.isEmpty {
                let text = annotation.text as NSString
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 16, weight: .semibold),
                    .foregroundColor: NSColor.white
                ]
                let size = text.size(withAttributes: attributes)
                let rect = CGRect(x: end.x + 8, y: end.y + 8, width: size.width + 16, height: size.height + 8)
                context.setFillColor(NSColor.black.withAlphaComponent(0.7).cgColor)
                context.addPath(CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil))
                context.fillPath()
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
                text.draw(at: CGPoint(x: rect.minX + 8, y: rect.minY + 4), withAttributes: attributes)
                NSGraphicsContext.restoreGraphicsState()
            }
        }
    }

    private static func prepared(_ image: CGImage, finish: FilmFinish) -> CGImage {
        var current = CIImage(cgImage: image)
        switch finish.cameraLook {
        case .natural:
            break
        case .warm:
            current = current.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: 6500, y: 0),
                "inputTargetNeutral": CIVector(x: 6500 - 1800 * finish.cameraLookStrength, y: 0)
            ])
        case .cool:
            current = current.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: 6500, y: 0),
                "inputTargetNeutral": CIVector(x: 6500 + 1800 * finish.cameraLookStrength, y: 0)
            ])
        case .mono:
            current = current.applyingFilter("CIPhotoEffectMono")
        }
        if finish.cameraSharpen > 0.02 {
            current = current.applyingFilter("CISharpenLuminance", parameters: [
                kCIInputSharpnessKey: finish.cameraSharpen
            ])
        }
        if finish.cameraCutout, let cut = cutout(image) {
            current = CIImage(cgImage: cut)
        }
        let extent = current.extent.integral
        return contextGPU.createCGImage(current, from: extent) ?? image
    }

    private static func cutout(_ image: CGImage) -> CGImage? {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .balanced
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([request])
        guard let mask = request.results?.first?.pixelBuffer else { return nil }
        let input = CIImage(cgImage: image)
        var maskImage = CIImage(cvPixelBuffer: mask)
        let scaleX = input.extent.width / max(maskImage.extent.width, 1)
        let scaleY = input.extent.height / max(maskImage.extent.height, 1)
        maskImage = maskImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        let clear = CIImage(color: .clear).cropped(to: input.extent)
        let blended = input.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: clear,
            kCIInputMaskImageKey: maskImage
        ])
        return contextGPU.createCGImage(blended, from: input.extent)
    }

    private static func blurred(_ image: CGImage, radius: Double) -> CGImage? {
        let input = CIImage(cgImage: image)
        let output = input
            .clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
            .cropped(to: input.extent)
        return contextGPU.createCGImage(output, from: input.extent)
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
