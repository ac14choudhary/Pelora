import AppKit
import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import ImageIO
import PeloraCore

@main
struct PeloraHarness {
    static func main() async {
        do {
            let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "/tmp/pelora-harness")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let report = try await run(root: root)
            let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
            FileHandle.standardOutput.write(data)
            FileHandle.standardOutput.write(Data("\n".utf8))
            if (report["failed"] as? Int ?? 1) > 0 {
                exit(1)
            }
        } catch {
            fputs("harness failed: \(error)\n", stderr)
            exit(1)
        }
    }

    static func run(root: URL) async throws -> [String: Any] {
        let project = root.appendingPathComponent("Film.pelora", isDirectory: true)
        try? FileManager.default.removeItem(at: project)
        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        let takeDir = project.appendingPathComponent("takes/one", isDirectory: true)
        try FileManager.default.createDirectory(at: takeDir, withIntermediateDirectories: true)

        let screenURL = takeDir.appendingPathComponent("screen.mov")
        let micURL = takeDir.appendingPathComponent("microphone.m4a")
        let poster = root.appendingPathComponent("source.png")
        try writePoster(to: poster, width: 640, height: 360)
        try runFFmpeg([
            "-y", "-loop", "1", "-i", poster.path,
            "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000",
            "-t", "2", "-r", "30",
            "-c:v", "libx264", "-pix_fmt", "yuv420p",
            "-c:a", "aac", "-shortest",
            screenURL.path
        ])
        try runFFmpeg([
            "-y", "-f", "lavfi", "-i", "sine=frequency=330:sample_rate=48000:duration=2",
            "-c:a", "aac", micURL.path
        ])

        let takeID = UUID()
        var samples: [CursorSample] = []
        for i in 0...60 {
            let t = Double(i) / 30.0
            let x = 0.18 + 0.08 * sin(t * 3)
            let y = 0.16 + 0.04 * cos(t * 2)
            samples.append(CursorSample(time: t, position: Vec2(x: x, y: y)))
        }
        let cursor = CursorTrack(
            samples: samples,
            clicks: [
                ClickEvent(time: 0.7, position: Vec2(x: 0.18, y: 0.16), button: .left, isDown: true),
                ClickEvent(time: 0.82, position: Vec2(x: 0.18, y: 0.16), button: .left, isDown: false)
            ]
        )
        let take = Take(
            id: takeID,
            name: "Take 1",
            duration: 2.0,
            pixelWidth: 640,
            pixelHeight: 360,
            screenFile: "takes/one/screen.mov",
            microphoneFile: "takes/one/microphone.m4a",
            systemAudioFile: "takes/one/screen.mov",
            cursor: cursor
        )

        var document = ProjectDocument(name: "Harness film")
        document.style.padding = 0.06
        document.style.webcam.visible = false
        document.style.showCaptions = false
        document.style.showShortcuts = false
        document.cursorStyle.hideWhenIdle = false
        document.cursorStyle.smoothing = 0.2
        document.cursorStyle.size = 1.8
        document.appendTake(take)
        document.export.longEdge = 640
        document.export.fps = 24
        document.export.quality = .draft
        try ProjectPackage.write(document, to: project)
        let reloaded = try ProjectPackage.read(from: project)
        guard reloaded.takes.count == 1, reloaded.timeline.clips.count == 1 else {
            throw HarnessError("project round trip lost the take")
        }

        var results: [[String: Any]] = []
        var failed = 0
        let formats: [ExportFormat] = [.mp4, .mov, .gif]
        let aspects: [AspectPreset] = [.wide, .vertical, .square, .portrait]

        for format in formats {
            for aspect in aspects {
                var exportDoc = reloaded
                exportDoc.export.format = format
                exportDoc.style.aspect = aspect
                exportDoc.export.longEdge = 640
                exportDoc.export.fps = format == .gif ? 10 : 24
                let destination = root.appendingPathComponent("export-\(aspect.rawValue).\(format.fileExtension)")
                try? FileManager.default.removeItem(at: destination)
                try await ExportService.export(
                    document: exportDoc,
                    projectDirectory: project,
                    to: destination
                ) { _ in }

                let check = try await inspect(
                    url: destination,
                    format: format,
                    aspect: aspect,
                    expectedDuration: exportDoc.timeline.outputDuration,
                    expectedFPS: exportDoc.export.fps
                )
                results.append(check)
                if (check["ok"] as? Bool) != true {
                    failed += 1
                }
            }
        }

        return [
            "failed": failed,
            "exports": results
        ]
    }

    static func inspect(
        url: URL,
        format: ExportFormat,
        aspect: AspectPreset,
        expectedDuration: Double,
        expectedFPS: Int
    ) async throws -> [String: Any] {
        let canvas = CanvasMath.size(aspect: aspect, longEdge: 640)
        var expectedWidth = canvas.width
        var expectedHeight = canvas.height
        if format == .gif {
            let longEdge = max(CGFloat(canvas.width), CGFloat(canvas.height))
            let maxEdge = min(longEdge, 960)
            let scale = maxEdge / max(longEdge, 1)
            expectedWidth = Int((CGFloat(canvas.width) * scale).rounded())
            expectedHeight = Int((CGFloat(canvas.height) * scale).rounded())
        }

        var reasons: [String] = []
        var duration = 0.0
        var width = 0
        var height = 0
        var fps = 0.0
        var audioCount = 0
        var frames: [CGImage] = []

        if format == .gif {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
                return failure(url: url, format: format, aspect: aspect, reason: "could not open gif")
            }
            let count = CGImageSourceGetCount(source)
            guard count > 0, let first = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                return failure(url: url, format: format, aspect: aspect, reason: "gif has no frames")
            }
            width = first.width
            height = first.height
            var delaySum = 0.0
            for index in 0..<count {
                let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
                let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
                let delay = (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
                delaySum += delay
            }
            duration = delaySum
            fps = count > 0 ? Double(count) / max(duration, 0.001) : 0
            let sampleIndexes = [0, min(count - 1, count / 2), count - 1]
            frames = sampleIndexes.compactMap { CGImageSourceCreateImageAtIndex(source, $0, nil) }
        } else {
            let asset = AVURLAsset(url: url)
            duration = try await asset.load(.duration).seconds
            let videoTracks = try await asset.loadTracks(withMediaType: .video)
            let audioTracks = try await asset.loadTracks(withMediaType: .audio)
            audioCount = audioTracks.count
            guard let video = videoTracks.first else {
                return failure(url: url, format: format, aspect: aspect, reason: "missing video track")
            }
            let natural = try await video.load(.naturalSize)
            let transform = try await video.load(.preferredTransform)
            let size = natural.applying(transform)
            width = Int(abs(size.width).rounded())
            height = Int(abs(size.height).rounded())
            fps = Double(try await video.load(.nominalFrameRate))
            frames = try sampleFrames(asset: asset, times: [0.15, 0.75, 1.4])
        }

        if abs(duration - expectedDuration) > 0.18 {
            reasons.append("duration \(duration) != \(expectedDuration)")
        }
        if width != expectedWidth || height != expectedHeight {
            reasons.append("size \(width)x\(height) != \(expectedWidth)x\(expectedHeight)")
        }
        if format != .gif {
            if audioCount == 0 {
                reasons.append("missing audio track")
            }
            let targetFPS = Double(expectedFPS)
            if fps > 0 && abs(fps - targetFPS) > 1.5 {
                reasons.append("fps \(fps) != \(targetFPS)")
            }
        }

        if frames.count < 3 {
            reasons.append("could not sample frames")
        } else {
            let zoomed = frames[1]
            if !containsPointer(zoomed) {
                reasons.append("pointer overlay missing")
            }
            if !looksZoomedTowardTopLeft(zoomed) {
                reasons.append("zoom crop did not favor the top-left action")
            }
        }

        var payload: [String: Any] = [
            "file": url.lastPathComponent,
            "format": format.rawValue,
            "aspect": aspect.label,
            "duration": duration,
            "width": width,
            "height": height,
            "fps": fps,
            "audioTracks": audioCount,
            "ok": reasons.isEmpty
        ]
        if !reasons.isEmpty {
            payload["reasons"] = reasons
        }
        return payload
    }

    static func failure(url: URL, format: ExportFormat, aspect: AspectPreset, reason: String) -> [String: Any] {
        [
            "file": url.lastPathComponent,
            "format": format.rawValue,
            "aspect": aspect.label,
            "ok": false,
            "reasons": [reason]
        ]
    }

    static func sampleFrames(asset: AVAsset, times: [Double]) throws -> [CGImage] {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.05, preferredTimescale: 600)
        return try times.map { time in
            try generator.copyCGImage(at: CMTime(seconds: time, preferredTimescale: 600), actualTime: nil)
        }
    }

    static func containsPointer(_ image: CGImage) -> Bool {
        let pixels = rgba(image)
        var white = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            if pixels[i] > 230 && pixels[i + 1] > 230 && pixels[i + 2] > 230 {
                white += 1
            }
        }
        return white > 12
    }

    static func looksZoomedTowardTopLeft(_ image: CGImage) -> Bool {
        // The synthetic take is red in the top-left. A click there should zoom into red.
        let pixels = rgba(image)
        let w = image.width
        let h = image.height
        var red = 0
        var blue = 0
        let x0 = w / 4
        let x1 = (w * 3) / 4
        let y0 = h / 4
        let y1 = (h * 3) / 4
        for y in y0..<y1 {
            for x in x0..<x1 {
                let i = (y * w + x) * 4
                let r = Int(pixels[i])
                let g = Int(pixels[i + 1])
                let b = Int(pixels[i + 2])
                if r > 140 && r > g + 30 && r > b + 30 { red += 1 }
                if b > 140 && b > r + 30 && b > g + 20 { blue += 1 }
            }
        }
        return red > blue && red > 40
    }

    static func rgba(_ image: CGImage) -> [UInt8] {
        let w = image.width
        let h = image.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = CGContext(
            data: &data,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return data
    }

    static func writePoster(to url: URL, width: Int, height: Int) throws {
        guard let image = makePoster(width: width, height: height) else {
            throw HarnessError("could not draw the source poster")
        }
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            throw HarnessError("could not open the poster")
        }
        CGImageDestinationAddImage(dest, image, nil)
        if !CGImageDestinationFinalize(dest) {
            throw HarnessError("could not write the poster")
        }
    }

    static func runFFmpeg(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/ffmpeg")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let text = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw HarnessError("ffmpeg failed: \(text)")
        }
    }

    static func makePoster(width: Int, height: Int) -> CGImage? {
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        // Bottom-left origin: paint visual top-left red.
        ctx.setFillColor(CGColor(red: 0.1, green: 0.2, blue: 0.95, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width / 2, height: height / 2))
        ctx.setFillColor(CGColor(red: 0.95, green: 0.85, blue: 0.1, alpha: 1))
        ctx.fill(CGRect(x: width / 2, y: 0, width: width / 2, height: height / 2))
        ctx.setFillColor(CGColor(red: 0.9, green: 0.12, blue: 0.1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: height / 2, width: width / 2, height: height / 2))
        ctx.setFillColor(CGColor(red: 0.1, green: 0.8, blue: 0.2, alpha: 1))
        ctx.fill(CGRect(x: width / 2, y: height / 2, width: width / 2, height: height / 2))
        return ctx.makeImage()
    }
}

struct HarnessError: LocalizedError {
    var message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
