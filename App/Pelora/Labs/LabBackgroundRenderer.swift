import CoreGraphics
import CoreText
import Foundation
import Metal
import MetalPerformanceShaders
import PeloraCore

/// The composer and preset thumbnails share the same shaders. The lock protects reusable
/// render targets until the GPU finishes and the pixels belong to the caller's bitmap.
final class LabBackgroundRenderer: @unchecked Sendable {
    static let shared: LabBackgroundRenderer? = {
        do { return try LabBackgroundRenderer() }
        catch {
            NSLog("Pelora motion backgrounds unavailable: %@", error.localizedDescription)
            return nil
        }
    }()

    private enum RenderError: Error { case unavailable }
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let fields: MTLComputePipelineState
    private let finish: MTLComputePipelineState
    private let paint: MTLRenderPipelineState
    private let atlas: MTLTexture
    private let lock = NSLock()
    private var output: MTLTexture?
    private var meadow: Meadow?
    private var brushesReady = false

    private static func resource(_ name: String, _ ext: String) -> URL {
        // The command-line media harness compiles these sources without an app bundle.
        Bundle.main.url(forResource: name, withExtension: ext) ??
            URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent(name + "." + ext)
    }

    /// Compiled pipelines and glyphs are immutable. Give video playback and
    /// swatches separate queues, render targets and cached Meadow layers.
    func makeWorker() -> LabBackgroundRenderer {
        LabBackgroundRenderer(sharing: self)
    }

    private init(sharing source: LabBackgroundRenderer) {
        device = source.device
        queue = device.makeCommandQueue() ?? source.queue
        fields = source.fields
        finish = source.finish
        paint = source.paint
        atlas = source.atlas
    }

    private init() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let atlas = Self.makeAtlas(device) else { throw RenderError.unavailable }
        self.device = device
        self.queue = queue
        self.atlas = atlas
        let source = try ["Fields", "Meadow"].map {
            try String(contentsOf: Self.resource($0, "msl.txt"), encoding: .utf8)
        }.joined(separator: "\n")
        let library = try device.makeLibrary(source: source, options: nil)
        guard let fieldFunction = library.makeFunction(name: "drawField"),
              let finishFunction = library.makeFunction(name: "finishMeadow") else { throw RenderError.unavailable }
        fields = try device.makeComputePipelineState(function: fieldFunction)
        finish = try device.makeComputePipelineState(function: finishFunction)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "strokeVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "strokeFragment")
        for index in 0...1 {
            let attachment = descriptor.colorAttachments[index]!
            attachment.pixelFormat = index == 0 ? .rgba8Unorm : .r8Unorm
            attachment.isBlendingEnabled = true
            attachment.sourceRGBBlendFactor = .one
            attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            attachment.sourceAlphaBlendFactor = .one
            attachment.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        paint = try device.makeRenderPipelineState(descriptor: descriptor)
    }

    private static func makeAtlas(_ device: MTLDevice) -> MTLTexture? {
        let symbols = ".:-=+*o#%@" + "+−×÷=≠≈≡±∞∑∏√∫∂∆∇∈∩∪⊕⊗⊙○◐◑◒◓◔◕□◇◊△▽◁▷☆✦✧✶✷✸✹✺✻✼❖※→←↑↓↔↕↗↘↙↖⇒⇔⟲⟳§¶†‡#&*%°"
        let w = 32 * symbols.count, h = 44
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: w, height: h, mipmapped: false)
        desc.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: desc),
              let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let pixels = context.data else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        for (i, symbol) in symbols.enumerated() {
            let text = NSAttributedString(string: String(symbol), attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Menlo-Bold" as CFString, i < 10 ? 38 : 25, nil),
                NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true
            ])
            let line = CTLineCreateWithAttributedString(text)
            let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            context.textPosition = CGPoint(x: CGFloat(32 * i + 16) - bounds.midX, y: 22 - bounds.midY)
            CTLineDraw(line, context)
        }
        texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: pixels, bytesPerRow: w)
        return texture
    }

    func thumbnail(_ preset: MotionPreset, time: Double) -> CGImage? {
        guard let context = CGContext(data: nil, width: 180, height: 108, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              draw(MotionBackground(preset: preset), at: time, into: context) else { return nil }
        return context.makeImage()
    }

    /// The frame composer provides a fresh RGBA8 bitmap, avoiding a full-size intermediate CGImage.
    func draw(_ motion: MotionBackground, at time: Double, into context: CGContext) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        // Prime both brush passes before publishing the first frame. The first cold draw
        // can round a small number of paint edges differently on Apple Silicon.
        if motion.preset.family == .meadow && !brushesReady {
            guard let scratch = CGContext(data: nil, width: 180, height: 108, bitsPerComponent: 8,
                                          bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                  render(motion, at: 0, into: scratch) else { return false }
            brushesReady = true
            meadow = nil
        }
        return render(motion, at: time, into: context)
    }

    private func render(_ motion: MotionBackground, at time: Double, into context: CGContext) -> Bool {
        let w = context.width, h = context.height
        guard context.bitsPerPixel == 32, let pixels = context.data,
              let command = queue.makeCommandBuffer() else { return false }
        if output?.width != w || output?.height != h {
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
            desc.usage = [.shaderWrite]
            desc.storageMode = .shared
            output = device.makeTexture(descriptor: desc)
        }
        guard let output else { return false }
        let seconds = Float(motion.phase(at: time))
        var params = SIMD4<Float>(Float(w), Float(h), seconds, 0)
        switch motion.preset {
        // Field IDs are explicit so reordering the picker cannot change a saved film.
        case .drift:     params.w = 0
        case .current:   params.w = 1
        case .eddy:      params.w = 2
        case .lagoon:    params.w = 3
        case .saffron:   params.w = 4
        case .cobalt:    params.w = 5
        case .diffusion: params.w = 6
        case .ribbons:   params.w = 7
        case .symbols:   params.w = 8
        case .cascade:   params.w = 9
        case .halo:      params.w = 10
        case .signal:    params.w = 11
        case .dawn:      params.w = 12
        case .aurora:    params.w = 13
        case .silk:      params.w = 14
        case .contours:  params.w = 15
        case .prism:     params.w = 16
        case .tides:     params.w = 17
        case .stardust:  params.w = 18
        case .bokeh:     params.w = 19
        case .eclipse:   params.w = 20
        case .daisies, .poppies, .night, .lilac, .honey, .frost:
            if meadow?.preset != motion.preset || meadow?.width != w || meadow?.height != h {
                meadow = Meadow(device, motion.preset, w, h)
            }
            guard let meadow, meadow.encode(command, paint, seconds) else { return false }
        }
        guard let encoder = command.makeComputeCommandEncoder() else { return false }
        encoder.setTexture(output, index: 0)
        if motion.preset.family == .meadow, let meadow {
            encoder.setComputePipelineState(finish)
            encoder.setTexture(meadow.colour, index: 1)
            encoder.setTexture(meadow.relief, index: 2)
            var grade = meadow.grade
            encoder.setBytes(&grade, length: MemoryLayout<UInt32>.size, index: 0)
        } else {
            encoder.setComputePipelineState(fields)
            encoder.setTexture(atlas, index: 1)
            encoder.setBytes(&params, length: MemoryLayout.size(ofValue: params), index: 0)
        }
        encoder.dispatchThreads(MTLSize(width: w, height: h, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
        encoder.endEncoding()
        command.commit()
        command.waitUntilCompleted()
        guard command.status == .completed else {
            meadow = nil
            return false
        }
        output.getBytes(pixels, bytesPerRow: context.bytesPerRow, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return true
    }

    private final class Meadow {
        let width: Int, height: Int
        let preset: MotionPreset
        let grade: UInt32
        let colour: MTLTexture, relief: MTLTexture
        private let ground: MTLTexture, groundRelief: MTLTexture
        private let strokes: MTLBuffer
        private let primer: MTLClearColor
        private let aspect: Float
        private let counts: [Int]
        private var prepared = false

        init?(_ device: MTLDevice, _ preset: MotionPreset, _ width: Int, _ height: Int) {
            self.width = width
            self.height = height
            self.preset = preset
            // Alternate paintings share the original brush geometry. Reflect the
            // scene and change the lighting and wind without loading new assets.
            let painting: MotionPreset
            switch preset {
            case .lilac: (painting, grade) = (.poppies, 1)
            case .honey: (painting, grade) = (.daisies, 2)
            case .frost: (painting, grade) = (.night, 3)
            default: (painting, grade) = (preset, 0)
            }
            let orientation = width > height ? "wide" : (width == height ? "square" : "tall")
            let url = LabBackgroundRenderer.resource("\(painting.rawValue)-\(orientation)", "brushes")
            // Tools/generate-meadows.mjs stores RGB, aspect and five stroke counts before the ribbons.
            guard let data = try? Data(contentsOf: url), data.count > 36 else { return nil }
            let header = data.withUnsafeBytes { $0.loadUnaligned(as: SIMD4<Float>.self) }
            primer = MTLClearColorMake(Double(header.x), Double(header.y), Double(header.z), 1)
            aspect = header.w
            counts = data.withUnsafeBytes { bytes in
                (0..<5).map { Int(bytes.loadUnaligned(fromByteOffset: 16 + $0 * 4, as: UInt32.self)) }
            }
            guard counts.reduce(0, +) * 28 * 4 == data.count - 36,
                  let buffer = data.withUnsafeBytes({ bytes in
                      device.makeBuffer(bytes: bytes.baseAddress!.advanced(by: 36), length: data.count - 36, options: .storageModeShared)
                  }) else { return nil }
            strokes = buffer
            func texture(_ format: MTLPixelFormat) -> MTLTexture? {
                let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
                desc.usage = [.renderTarget, .shaderRead, .shaderWrite]
                desc.storageMode = .private
                return device.makeTexture(descriptor: desc)
            }
            guard let colour = texture(.rgba8Unorm), let ground = texture(.rgba8Unorm),
                  let relief = texture(.r8Unorm), let groundRelief = texture(.r8Unorm) else { return nil }
            self.colour = colour
            self.ground = ground
            self.relief = relief
            self.groundRelief = groundRelief
        }

        func encode(_ command: MTLCommandBuffer, _ pipeline: MTLRenderPipelineState, _ time: Float) -> Bool {
            func layer(_ range: Range<Int>, _ target: MTLTexture, _ depth: MTLTexture, at t: Float) -> Bool {
                let pass = MTLRenderPassDescriptor()
                for (i, texture) in [target, depth].enumerated() {
                    let attachment = pass.colorAttachments[i]!
                    attachment.texture = texture
                    attachment.loadAction = range.lowerBound == 0 ? .clear : .load
                    attachment.clearColor = i == 0 ? primer : MTLClearColorMake(0, 0, 0, 0)
                    attachment.storeAction = .store
                }
                guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return false }
                var params = SIMD4<Float>(Float(width), Float(height), t, aspect)
                var threadSize = max(2.6, Float(height) / 270)
                encoder.setRenderPipelineState(pipeline)
                encoder.setVertexBuffer(strokes, offset: 0, index: 0)
                encoder.setVertexBytes(&params, length: MemoryLayout.size(ofValue: params), index: 1)
                encoder.setFragmentBytes(&threadSize, length: MemoryLayout<Float>.size, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 30,
                                       instanceCount: counts[range].reduce(0, +),
                                       baseInstance: counts.prefix(range.lowerBound).reduce(0, +))
                encoder.endEncoding()
                return true
            }
            // Paint the sky, distant flowers and ground just once. Only the mid and near
            // layers need to follow the wind when playback advances or the user seeks.
            if !prepared {
                guard layer(0..<1, ground, groundRelief, at: -1) else { return false }
                func soften(_ from: MTLTexture, _ to: MTLTexture, _ scale: Float) {
                    let blur = MPSImageGaussianBlur(device: command.device, sigma: scale * Float(height))
                    blur.edgeMode = .clamp
                    blur.encode(commandBuffer: command, sourceTexture: from, destinationTexture: to)
                }
                soften(ground, colour, 0.03)
                soften(groundRelief, relief, 0.03)
                guard layer(1..<2, colour, relief, at: -1) else { return false }
                soften(colour, ground, 0.0105)
                soften(relief, groundRelief, 0.0105)
                guard layer(2..<3, ground, groundRelief, at: -1) else { return false }
                prepared = true
            }
            guard let copy = command.makeBlitCommandEncoder() else { return false }
            copy.copy(from: ground, to: colour)
            copy.copy(from: groundRelief, to: relief)
            copy.endEncoding()
            let wind: Float
            switch preset {
            case .lilac: wind = time * 0.82 + 2.5
            case .honey: wind = time * 1.12 + 1.8
            case .frost: wind = time * 0.58 + 4.1
            default: wind = time
            }
            return layer(3..<5, colour, relief, at: wind)
        }
    }
}
