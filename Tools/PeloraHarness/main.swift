import AppKit
import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import ImageIO
import PeloraCore
import ScreenCaptureKit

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

        var extras = try await extraChecks(document: reloaded, project: project, root: root)
        extras.append(contentsOf: try await renderChecks(root: root, document: reloaded, project: project))
        extras.append(contentsOf: try await workflowChecks(root: root, movie: screenURL, audio: micURL))
        var fresh = ProjectDocument()
        fresh.appendRecording(take)
        fresh.timeline.clips[0].sourceEnd = 0.4
        let defaultFile = root.appendingPathComponent("new-film.mp4")
        try await ExportService.export(document: fresh, projectDirectory: project, to: defaultFile) { _ in }
        let track = try await AVURLAsset(url: defaultFile).loadTracks(withMediaType: .video).first
        let size = try await track?.load(.naturalSize)
        extras.append(["feature": "New film renders the Full HD size shown in the editor",
                       "ok": size == CGSize(width: 1920, height: 1080) &&
                             fresh.export.sizeLabel(fresh.export.longEdge, aspect: fresh.style.aspect) == "1920 × 1080"])
        extras.append(contentsOf: try await dashboardChecks(root: root, movie: screenURL, mp4: defaultFile, audioOnly: micURL))
        extras.append(contentsOf: try await phraseChecks(root: root))
        extras.append(contentsOf: try await backgroundChecks(document: reloaded, project: project, root: root))
        extras.append(contentsOf: await previewChecks(document: reloaded, project: project))
        extras.append(contentsOf: await cameraPreviewChecks())
        extras.append(contentsOf: await motionPlaybackChecks(document: reloaded, project: project))
        results.append(contentsOf: extras)
        failed += extras.filter { ($0["ok"] as? Bool) != true }.count

        return [
            "failed": failed,
            "exports": results
        ]
    }

    @MainActor
    static func dashboardChecks(root: URL, movie: URL, mp4: URL, audioOnly: URL) async throws -> [[String: Any]] {
        let files = FileManager.default
        let library = root.appendingPathComponent("Imports-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: library, withIntermediateDirectories: true)
        let model = AppModel(persistsPreferences: false, projectsFolder: library)
        var results: [[String: Any]] = []
        func check(_ name: String, _ pass: Bool) {
            results.append(["feature": name, "ok": pass])
        }

        check("Launch opens the dashboard", model.workspace == .dashboard && !model.busy && model.projectURL == nil)
        model.presentRecorder()
        let recorder = model.workspace == .recorder
        model.presentDashboard()
        check("Recording setup returns to the dashboard without a take", recorder && model.workspace == .dashboard &&
              !model.isRecording && model.projectURL == nil)
        model.isExporting = true
        await model.importVideos([movie])
        model.isExporting = false
        await model.importVideos([])
        check("Import ignores busy and empty requests", model.projectURL == nil && model.document.takes.isEmpty && model.lastError == nil)

        await model.importVideos([movie, audioOnly])
        let leftovers = try files.contentsOfDirectory(atPath: library.path)
        check("A mixed invalid import leaves no empty film", model.workspace == .dashboard && model.lastError != nil &&
              !model.busy && model.projectURL == nil && model.recentProjects.isEmpty && leftovers.isEmpty)

        await model.importVideos([movie])
        guard let project = model.projectURL, let take = model.document.takes.first else {
            throw HarnessError(model.lastError ?? "Dashboard import did not create a film")
        }
        let first = try ProjectPackage.read(from: project)
        let copy = project.appendingPathComponent(take.screenFile)
        check("Direct import creates an editable Full HD film with its own media", model.workspace == .editor &&
              !model.busy && model.lastError == nil && model.selectedClipIndex == 0 && first.takes == [take] &&
              first.style.aspect == .wide && first.export.longEdge == 1920 && take.pixelWidth == 640 && take.pixelHeight == 360 &&
              copy != movie && files.contentsEqual(atPath: copy.path, andPath: movie.path))
        guard let sound = try await ExportService.previewSoundtrack(document: first, projectDirectory: project) else {
            throw HarnessError("Imported movie lost its audio")
        }
        let levels = try await tones(sound.composition, mix: sound.mix)
        check("Editor plays the imported movie’s embedded audio", levels.mac > 0.02)

        await model.importVideos([mp4, audioOnly])
        let saved = try ProjectPackage.read(from: project)
        let folders = try files.contentsOfDirectory(atPath: project.appendingPathComponent("takes").path)
        check("Failed append preserves the film, manifest and media", model.lastError != nil && !model.busy &&
              model.document == first && saved == first && folders.count == 1 && files.fileExists(atPath: copy.path))

        await model.importVideos([mp4, movie])
        let takes = model.document.takes
        check("Editor appends videos in order and selects the first addition", model.lastError == nil &&
              model.projectURL == project && takes.map(\.name) == [take.name, mp4.deletingPathExtension().lastPathComponent, take.name] &&
              model.document.timeline.clips.map(\.takeID) == takes.map(\.id) && model.selectedClipIndex == 1 &&
              model.playhead == first.timeline.outputDuration && takes[1].screenFile.hasSuffix(".mp4"))

        model.document.name = "Edited import"
        model.presentDashboard()
        check("Returning to the dashboard clears the editor and keeps the recent film", model.workspace == .dashboard &&
              model.projectURL == nil && model.document.takes.isEmpty && !model.canUndo && model.recentProjects == [project])
        model.openRecent(project)
        check("Opening the recent film restores edits and all clips", model.workspace == .editor &&
              model.document.name == "Edited import" && model.document.takes == takes && model.selectedClipIndex == 1 &&
              model.filmTitle(for: project) == "Edited import")
        model.presentDashboard()
        await model.importVideos([mp4])
        check("A second import from the dashboard starts a separate film", model.workspace == .editor &&
              model.projectURL != project && model.document.takes.count == 1 && model.recentProjects.count == 2)
        // A regular file in place of the package prevents writing its manifest.
        let blocked = library.appendingPathComponent("blocked")
        try Data().write(to: blocked)
        model.projectURL = blocked
        model.presentDashboard()
        check("Home preserves the editor on a save failure", model.workspace == .editor &&
              model.lastError != nil && model.document.takes.count == 1)
        return results
    }

    @MainActor
    static func phraseChecks(root: URL) async throws -> [[String: Any]] {
        let poster = root.appendingPathComponent("phrases.png")
        let movie = root.appendingPathComponent("phrases.mov")
        let library = root.appendingPathComponent("Privacy-\(UUID().uuidString)", isDirectory: true)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1280, pixelsHigh: 720,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0) else { throw HarnessError("could not allocate privacy fixture") }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 1280, height: 720).fill()
        ("Beacon Labs" as NSString).draw(at: CGPoint(x: 130, y: 525),
            withAttributes: [.font: NSFont.systemFont(ofSize: 70, weight: .bold), .foregroundColor: NSColor.black])
        ("hello@example.com" as NSString).draw(at: CGPoint(x: 130, y: 345),
            withAttributes: [.font: NSFont.systemFont(ofSize: 50), .foregroundColor: NSColor.black])
        NSGraphicsContext.restoreGraphicsState()
        try rep.representation(using: .png, properties: [:])?.write(to: poster)
        try runFFmpeg(["-y", "-loop", "1", "-i", poster.path, "-t", "1", "-r", "30",
                       "-c:v", "libx264", "-pix_fmt", "yuv420p", movie.path])
        let clip = Clip(takeID: UUID(), sourceStart: 0, sourceEnd: 1)
        let fallback = try await PrivacyScanner.textMasks(
            url: movie, clip: clip, frameTime: nil, phrases: ["beacon labs"],
            recognizeText: { image, phrases, fast in
                guard fast else { throw HarnessError("Simulated unavailable accurate recognizer") }
                return try VisionRedactor.regions(in: image, phrases: phrases, fast: true)
            }, progress: { _ in }
        )
        let complete = ["phrase", "email"].allSatisfy { label in
            let series = fallback.masks.filter { $0.label == label }
            return series.contains { $0.contains(sourceTime: 0) } &&
                series.contains { $0.contains(sourceTime: 0.99) }
        }
        let model = AppModel(persistsPreferences: false, projectsFolder: library)
        await model.importVideos([movie])
        guard let project = model.projectURL else { throw HarnessError("privacy fixture import failed") }
        model.addManualMask()
        let manual = model.document.masks
        model.privacyPhraseText = "beacon labs"
        model.hideSensitiveOnTake()
        let blocked = !model.canExport && model.isScanningText
        model.cancelTextScan()
        let cancelled = model.canExport && !model.isScanningText
        model.hideSensitiveOnTake()
        while model.isScanningText { try await Task.sleep(for: .milliseconds(50)) }
        let masks = model.document.masks
        let found = model.canExport && model.finish.hideSensitive && model.lastError == nil &&
            masks.contains { $0.label == "phrase" } && masks.contains { $0.label == "email" }
        let scanStatus = model.lastError ?? model.statusMessage
        model.undo()
        let restored = model.document.masks == manual
        model.redo()
        model.presentDashboard()
        let cleared = model.privacyPhraseText.isEmpty
        model.openRecent(project)
        let data = try Data(contentsOf: project.appendingPathComponent(ProjectPackage.manifestName))
        let privateManifest = !String(decoding: data, as: UTF8.self).lowercased().contains("beacon")
        return [
            ["feature": "Unavailable accurate recognition retries the first frame and covers the full clip",
             "ok": fallback.usedFallback && complete],
            ["feature": "Scan blocks export, cancels, restarts and covers a local phrase and email",
             "ok": blocked && cancelled && found, "status": scanStatus],
            ["feature": "Privacy undo, redo and reopen preserve covers without storing search terms",
             "ok": restored && found && cleared && model.document.masks == masks && privateManifest]
        ]
    }

    static func backgroundChecks(document: ProjectDocument, project: URL, root: URL) async throws -> [[String: Any]] {
        var checks: [[String: Any]] = []
        guard let renderer = LabBackgroundRenderer.shared else { throw HarnessError("Metal backgrounds unavailable") }
        for preset in MotionPreset.allCases {
            let sizes = preset.family == .meadow ? [(640, 360), (360, 640), (400, 400)] : [(640, 360)]
            for (w, h) in sizes {
                guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                    throw HarnessError("could not allocate background surface")
                }
                func pixels(_ time: Double, speed: Double = 1) throws -> Data {
                    let motion = MotionBackground(preset: preset, speed: speed)
                    guard renderer.draw(motion, at: time, into: context), let bytes = context.data else {
                        throw HarnessError("could not draw \(preset)")
                    }
                    return Data(bytes: bytes, count: w * h * 4)
                }
                if preset.family == .meadow {
                    // On a cold GPU the very first animated brush pass can round edges
                    // differently. Bound that difference separately, then test seeks and
                    // speed changes below with exact byte comparisons on the warm pipeline.
                    let first = try pixels(0)
                    _ = try pixels(1)
                    let repeated = try pixels(0)
                    var changed = 0, maxDelta = 0
                    if first != repeated {
                        for i in first.indices where first[i] != repeated[i] {
                            changed += 1
                            maxDelta = max(maxDelta, abs(Int(first[i]) - Int(repeated[i])))
                        }
                    }
                    checks.append(["feature": "\(preset) \(w)×\(h) initial brush pass",
                                   "changedChannels": changed, "maxDelta": maxDelta,
                                   "ok": maxDelta <= 12 && changed * 500 <= first.count])
                }
                let start = try pixels(0), later = try pixels(1)
                let replay = try pixels(0), stopped = try pixels(1, speed: 0), twice = try pixels(0.5, speed: 2)
                checks.append(["feature": "\(preset) \(w)×\(h) motion, seek and speed",
                               "ok": start != later && start == replay && start == stopped && later == twice])
            }
        }

        for preset in [MotionPreset.drift, .ribbons, .daisies, .lagoon, .halo, .honey, .aurora, .prism, .bokeh] {
            var film = document
            film.style = StageStyle()
            film.style.background = BackgroundStyle(kind: .motion, motion: MotionBackground(preset: preset))
            film.export.format = .mp4
            film.export.fps = 60
            film.export.longEdge = 640
            let url = root.appendingPathComponent("motion-\(preset.rawValue).mp4")
            try await ExportService.export(document: film, projectDirectory: project, to: url) { _ in }
            var check = try await inspect(url: url, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 60)
            let frames = try sampleFrames(asset: AVURLAsset(url: url), times: [0, 1], exact: true)
            // Only inspect the outside of the canvas. Pointer and zoom motion must not count.
            guard frames.count == 2 else { throw HarnessError("motion export missing a frame") }
            let first = rgba(frames[0]), second = rgba(frames[1])
            var changed = 0
            for y in 0..<360 {
                for x in 0..<640 where x < 48 || x >= 592 || y < 30 || y >= 330 {
                    let i = (y * 640 + x) * 4
                    if abs(Int(first[i+1]) - Int(second[i+1])) > 18 { changed += 1 }
                }
            }
            check["changedMarginPixels"] = changed
            if changed < 300 {
                check["ok"] = false
                check["reasons"] = ["background did not move in the encoded film"]
            }
            checks.append(check)
        }
        return checks
    }


    static func extraChecks(document: ProjectDocument, project: URL, root: URL) async throws -> [[String: Any]] {
        var results: [[String: Any]] = []
        var guided = document
        let sampler = MediaSampler()
        func guideFrame() -> [UInt8]? {
            guard let frame = ExportService.renderFrame(document: guided, projectDirectory: project, time: 0.8,
                                                        canvas: CGSize(width: 640, height: 360), sampler: sampler) else { return nil }
            return rgba(frame)
        }
        let original = guideFrame()
        var guideFinish = guided.resolvedFinish
        guideFinish.socialGuide = true
        guided.finish = guideFinish
        guided.style.framingGuide = .shorts
        results.append(["feature": "Framing guides never enter export or copied frames",
                        "ok": original != nil && guideFrame() == original])
        guided.masks = [MaskRegion(takeID: guided.takes[0].id, sourceStart: 0, sourceEnd: 1,
                                   rect: Rect2(x: 0.12, y: 0.1, width: 0.15, height: 0.15), label: "manual", blur: true)]
        let covered = guideFrame()
        guideFinish.focusGlass = true
        guided.finish = guideFinish
        results.append(["feature": "Magnifier cannot repeat the original picture during a cover",
                        "ok": covered != nil && guideFrame() == covered])
        guided = document
        guided.export.format = .gif
        guided.export.longEdge = 640
        guided.export.gifRepeats = 2
        let loopURL = root.appendingPathComponent("repeat-twice.gif")
        try await ExportService.export(document: guided, projectDirectory: project, to: loopURL) { _ in }
        if let source = CGImageSourceCreateWithURL(loopURL as CFURL, nil),
           let props = CGImageSourceCopyProperties(source, nil) as? [String: Any],
           let gif = props[kCGImagePropertyGIFDictionary as String] as? [String: Any] {
            results.append(["feature": "GIF repeat count survives encoding",
                            "ok": (gif[kCGImagePropertyGIFLoopCount as String] as? Int) == 2])
        } else { throw HarnessError("Could not inspect GIF properties") }
        // A 30 Hz, static source still needs a distinct camera pose at each
        // export timestamp. Verify both the cadence and the actual motion.
        var smooth = document
        smooth.export.format = .mp4
        smooth.export.fps = 60
        smooth.style = StageStyle()
        let smoothURL = root.appendingPathComponent("export-zoom-60.mp4")
        try await ExportService.export(document: smooth, projectDirectory: project, to: smoothURL) { _ in }
        var motion = try await inspect(url: smoothURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 60)
        let smoothAsset = AVURLAsset(url: smoothURL)
        let positions = try sampleFrames(asset: smoothAsset, times: (6...30).map { Double($0) / 60 }, exact: true).compactMap { image -> Int? in
            let pixels = rgba(image)
            // The red/green boundary travels right as the upper left fills the frame.
            let y = image.height * 2 / 3
            return (image.width / 3..<(image.width * 7 / 8)).first { x in
                let i = (y * image.width + x) * 4
                return Int(pixels[i+1]) - Int(pixels[i]) > 100
            }
        }
        motion["distinctBoundaryPositions"] = Set(positions).count
        if Set(positions).count < 20 {
            motion["ok"] = false
            motion["reasons"] = ["60 fps zoom reused too many positions during the ramp"]
        }
        results.append(motion)
        for aspect in [AspectPreset.classic, .tall] {
            var exportDoc = document
            exportDoc.export.format = .mp4
            exportDoc.style.aspect = aspect
            exportDoc.export.longEdge = 640
            exportDoc.export.fps = 24
            let destination = root.appendingPathComponent("export-\(aspect.rawValue).mp4")
            try await ExportService.export(document: exportDoc, projectDirectory: project, to: destination) { _ in }
            results.append(try await inspect(url: destination, format: .mp4, aspect: aspect, expectedDuration: 2, expectedFPS: 24))
        }

        var prores = document
        prores.export.format = .prores
        prores.export.longEdge = 640
        prores.export.fps = 24
        let proresURL = root.appendingPathComponent("export-wide-prores.mov")
        try await ExportService.export(document: prores, projectDirectory: project, to: proresURL) { _ in }
        results.append(try await inspect(url: proresURL, format: .prores, aspect: .wide, expectedDuration: 2, expectedFPS: 24))

        let music = project.appendingPathComponent("music/bed.m4a")
        try FileManager.default.createDirectory(at: music.deletingLastPathComponent(), withIntermediateDirectories: true)
        try runFFmpeg(["-y", "-f", "lavfi", "-i", "sine=frequency=220:sample_rate=48000:duration=0.6", "-c:a", "aac", music.path])
        var musical = document
        musical.export.format = .mp4
        musical.export.longEdge = 640
        musical.export.fps = 24
        var finish = musical.resolvedFinish
        finish.musicFile = "music/bed.m4a"
        finish.musicVolume = 0.3
        finish.clickSounds = true
        finish.loopCursor = true
        finish.crop = Rect2(x: 0, y: 0, width: 0.48, height: 1)
        musical.finish = finish
        musical.zooms = []
        musical.zoomSettings.enabled = false
        let musicalURL = root.appendingPathComponent("export-finish.mp4")
        try await ExportService.export(document: musical, projectDirectory: project, to: musicalURL) { _ in }
        var musicalCheck = try await inspect(url: musicalURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let asset = AVURLAsset(url: musicalURL)
        let frames = try sampleFrames(asset: asset, times: [0.05, 1.95])
        if frames.count == 2, let start = pointerCenter(frames[0]), let end = pointerCenter(frames[1]) {
            let distance = hypot(start.x - end.x, start.y - end.y)
            if distance > 80 {
                musicalCheck["ok"] = false
                musicalCheck["reasons"] = ["looped pointer ended \(Int(distance)) px from its start"]
            }
        } else {
            musicalCheck["ok"] = false
            musicalCheck["reasons"] = ["looped pointer was not visible at both ends"]
        }
        if frames.count == 2 {
            let left = leftHalfIsWarm(frames[0])
            if !left {
                musicalCheck["ok"] = false
                var reasons = musicalCheck["reasons"] as? [String] ?? []
                reasons.append("crop did not keep the left side of the take")
                musicalCheck["reasons"] = reasons
            }
        }
        results.append(musicalCheck)

        var finishedLook = document
        finishedLook.export.format = .mp4
        finishedLook.export.longEdge = 640
        finishedLook.export.fps = 24
        finishedLook.zooms = []
        finishedLook.zoomSettings.enabled = false
        finishedLook.style.showCaptions = true
        finishedLook.captions = [
            CaptionCue(takeID: document.takes[0].id, sourceStart: 0.2, sourceEnd: 1.6, text: "Pelora keeps the pointer")
        ]
        var look = finishedLook.resolvedFinish
        look.deviceFrame = true
        look.captionScale = 1.2
        look.annotations = [
            FilmAnnotation(
                takeID: document.takes[0].id,
                sourceStart: 0.1,
                sourceEnd: 1.8,
                kind: .label,
                start: Vec2(x: 0.4, y: 0.4),
                end: Vec2(x: 0.62, y: 0.55),
                text: "Here"
            )
        ]
        finishedLook.finish = look
        let lookURL = root.appendingPathComponent("export-look.mp4")
        try await ExportService.export(document: finishedLook, projectDirectory: project, to: lookURL) { _ in }
        var lookCheck = try await inspect(url: lookURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let lookFrames = try sampleFrames(asset: AVURLAsset(url: lookURL), times: [0.8])
        if let frame = lookFrames.first, !containsBrightCaption(frame) {
            lookCheck["ok"] = false
            lookCheck["reasons"] = ["caption or label pixels were missing"]
        }
        results.append(lookCheck)

        results.append(contentsOf: try await requiredChecks(document: document, project: project, root: root))
        return results
    }

    static func requiredChecks(document: ProjectDocument, project: URL, root: URL) async throws -> [[String: Any]] {
        var results: [[String: Any]] = []
        let takeID = document.takes[0].id

        var loupe = document
        loupe.export.format = .mp4
        loupe.export.longEdge = 640
        loupe.export.fps = 24
        loupe.zooms = []
        loupe.zoomSettings.enabled = false
        var loupeFinish = loupe.resolvedFinish
        loupeFinish.focusGlass = true
        loupeFinish.loupeSize = 0.34
        loupeFinish.loupeStrength = 2.4
        loupe.finish = loupeFinish
        let loupeURL = root.appendingPathComponent("export-loupe.mp4")
        try await ExportService.export(document: loupe, projectDirectory: project, to: loupeURL) { _ in }
        var loupeCheck = try await inspect(url: loupeURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let loupeFrames = try sampleFrames(asset: AVURLAsset(url: loupeURL), times: [0.7])
        if let frame = loupeFrames.first, !containsLoupeRing(frame) {
            loupeCheck["ok"] = false
            loupeCheck["reasons"] = ["glass loupe ring was missing near the pointer"]
        }
        results.append(loupeCheck)

        var covered = document
        covered.export.format = .mp4
        covered.export.longEdge = 640
        covered.export.fps = 24
        covered.zooms = []
        covered.zoomSettings.enabled = false
        var coverFinish = covered.resolvedFinish
        coverFinish.hideSensitive = true
        covered.finish = coverFinish
        covered.masks = [
            MaskRegion(
                takeID: takeID,
                sourceStart: 0,
                sourceEnd: 2,
                rect: Rect2(x: 0.42, y: 0.18, width: 0.16, height: 0.64),
                label: "email",
                blur: true
            )
        ]
        let coverURL = root.appendingPathComponent("export-cover.mp4")
        try await ExportService.export(document: covered, projectDirectory: project, to: coverURL) { _ in }
        var coverCheck = try await inspect(url: coverURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let plainURL = root.appendingPathComponent("export-plain.mp4")
        var plain = covered
        plain.masks = []
        try await ExportService.export(document: plain, projectDirectory: project, to: plainURL) { _ in }
        let coverFrames = try sampleFrames(asset: AVURLAsset(url: coverURL), times: [0.8])
        let plainFrames = try sampleFrames(asset: AVURLAsset(url: plainURL), times: [0.8])
        if let coveredFrame = coverFrames.first, let plainFrame = plainFrames.first,
           midtoneCount(coveredFrame) <= midtoneCount(plainFrame) + 30 {
            coverCheck["ok"] = false
            coverCheck["reasons"] = ["blurred cover did not soften the color boundary"]
        }
        results.append(coverCheck)

        var faces = document
        faces.export.format = .mp4
        faces.export.longEdge = 640
        faces.export.fps = 24
        faces.zooms = []
        faces.zoomSettings.enabled = false
        var faceFinish = faces.resolvedFinish
        faceFinish.faceBlurTakes = [takeID]
        faces.finish = faceFinish
        faces.masks = [
            MaskRegion(
                takeID: takeID,
                sourceStart: 0,
                sourceEnd: 2,
                rect: Rect2(x: 0.42, y: 0.18, width: 0.16, height: 0.64),
                label: "face",
                blur: true
            )
        ]
        let faceURL = root.appendingPathComponent("export-face.mp4")
        try await ExportService.export(document: faces, projectDirectory: project, to: faceURL) { _ in }
        var faceCheck = try await inspect(url: faceURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let faceFrames = try sampleFrames(asset: AVURLAsset(url: faceURL), times: [0.8])
        if let faceFrame = faceFrames.first, let plainFrame = plainFrames.first,
           midtoneCount(faceFrame) <= midtoneCount(plainFrame) + 30 {
            faceCheck["ok"] = false
            faceCheck["reasons"] = ["face blur did not soften the covered region"]
        }
        var faceOff = faces
        var faceOffFinish = faceOff.resolvedFinish
        faceOffFinish.faceBlurTakes = []
        faceOff.finish = faceOffFinish
        let faceOffURL = root.appendingPathComponent("export-face-off.mp4")
        try await ExportService.export(document: faceOff, projectDirectory: project, to: faceOffURL) { _ in }
        let faceOffFrames = try sampleFrames(asset: AVURLAsset(url: faceOffURL), times: [0.8])
        if let offFrame = faceOffFrames.first, let plainFrame = plainFrames.first,
           abs(midtoneCount(offFrame) - midtoneCount(plainFrame)) > 40 {
            faceCheck["ok"] = false
            var reasons = faceCheck["reasons"] as? [String] ?? []
            reasons.append("face blur stayed on after the take toggle was turned off")
            faceCheck["reasons"] = reasons
        }
        results.append(faceCheck)

        var ripple = document
        ripple.export.format = .mp4
        ripple.export.longEdge = 640
        ripple.export.fps = 24
        ripple.zooms = []
        ripple.zoomSettings.enabled = false
        ripple.cursorStyle.clickHighlight = true
        var rippleFinish = ripple.resolvedFinish
        rippleFinish.clickMark = .ripple
        rippleFinish.clickScale = 1.6
        rippleFinish.clickTint = RGBAColor(r: 0.77, g: 0.42, b: 0.23)
        ripple.finish = rippleFinish
        let rippleURL = root.appendingPathComponent("export-ripple.mp4")
        try await ExportService.export(document: ripple, projectDirectory: project, to: rippleURL) { _ in }
        var rippleCheck = try await inspect(url: rippleURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let rippleFrames = try sampleFrames(asset: AVURLAsset(url: rippleURL), times: [0.76])
        if let frame = rippleFrames.first, clayCount(frame) < 18 {
            rippleCheck["ok"] = false
            rippleCheck["reasons"] = ["ripple click pixels were missing"]
        }
        results.append(rippleCheck)

        var keys = document
        keys.export.format = .mp4
        keys.export.longEdge = 640
        keys.export.fps = 24
        keys.zooms = []
        keys.zoomSettings.enabled = false
        keys.style.showShortcuts = true
        keys.takes[0].cursor.keys = [KeyEvent(time: 0.4, label: "⌘K", isShortcut: true, isTyping: false)]
        var keyFinish = keys.resolvedFinish
        keyFinish.shortcutKeycaps = true
        keys.finish = keyFinish
        let keysURL = root.appendingPathComponent("export-keys.mp4")
        try await ExportService.export(document: keys, projectDirectory: project, to: keysURL) { _ in }
        var keysCheck = try await inspect(url: keysURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let keyFrames = try sampleFrames(asset: AVURLAsset(url: keysURL), times: [0.7])
        if let frame = keyFrames.first, !containsShortcutKeycaps(frame) {
            keysCheck["ok"] = false
            keysCheck["reasons"] = ["shortcut keycaps were missing"]
        }
        results.append(keysCheck)

        let cameraPoster = root.appendingPathComponent("camera.png")
        try writeSolid(to: cameraPoster, width: 320, height: 240, red: 0.85, green: 0.12, blue: 0.72)
        let cameraURL = project.appendingPathComponent("takes/one/camera.mov")
        try runFFmpeg([
            "-y", "-loop", "1", "-i", cameraPoster.path,
            "-vf", "negate=enable='gte(t,1)'",
            "-t", "2", "-r", "30", "-c:v", "libx264", "-pix_fmt", "yuv420p",
            cameraURL.path
        ])
        var split = document
        split.export.format = .mp4
        split.export.longEdge = 640
        split.export.fps = 24
        split.zooms = []
        split.zoomSettings.enabled = false
        split.takes[0].cameraFile = "takes/one/camera.mov"
        var splitFinish = split.resolvedFinish
        splitFinish.cameraStage = .split
        splitFinish.splitAxis = .sideBySide
        split.finish = splitFinish
        let splitURL = root.appendingPathComponent("export-split.mp4")
        try await ExportService.export(document: split, projectDirectory: project, to: splitURL) { _ in }
        var splitCheck = try await inspect(url: splitURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let splitFrames = try sampleFrames(asset: AVURLAsset(url: splitURL), times: [0.8])
        if (splitFrames.first.map { magentaCount($0, region: .right) } ?? 0) < 10_000 {
            splitCheck["ok"] = false
            splitCheck["reasons"] = ["side-by-side camera pane was missing"]
        }
        results.append(splitCheck)

        var stacked = split
        var stackedFinish = stacked.resolvedFinish
        stackedFinish.splitAxis = .stacked
        stacked.finish = stackedFinish
        stacked.layouts = [
            LayoutSegment(outputStart: 0, outputEnd: 2, webcam: stacked.style.webcam, stage: .split, splitAxis: .stacked)
        ]
        let stackedURL = root.appendingPathComponent("export-stacked.mp4")
        try await ExportService.export(document: stacked, projectDirectory: project, to: stackedURL) { _ in }
        var stackedCheck = try await inspect(url: stackedURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let stackedFrames = try sampleFrames(asset: AVURLAsset(url: stackedURL), times: [0.8])
        if (stackedFrames.first.map { magentaCount($0, region: .bottom) } ?? 0) < 10_000 {
            stackedCheck["ok"] = false
            stackedCheck["reasons"] = ["stacked camera pane was missing"]
        }
        results.append(stackedCheck)

        var prores = document
        prores.export.format = .prores
        prores.export.proresProfile = .fourFourFour
        prores.export.longEdge = 640
        prores.export.fps = 24
        prores.zooms = []
        var alphaFinish = prores.resolvedFinish
        alphaFinish.transparentBackdrop = true
        prores.finish = alphaFinish
        let proresURL = root.appendingPathComponent("export-prores-4444.mov")
        try await ExportService.export(document: prores, projectDirectory: project, to: proresURL) { _ in }
        var proresCheck = try await inspect(url: proresURL, format: .prores, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let probe = try probeVideo(proresURL)
        if !probe.contains("ap4h") {
            proresCheck["ok"] = false
            proresCheck["reasons"] = ["ProRes 4444 profile was missing: \(probe)"]
        }
        let alphaPNG = root.appendingPathComponent("prores-alpha.png")
        try runFFmpeg(["-y", "-ss", "0.4", "-i", proresURL.path, "-frames:v", "1", "-pix_fmt", "rgba", alphaPNG.path])
        if let alphaImage = loadPNG(alphaPNG), cornerAlpha(alphaImage) > 40 {
            proresCheck["ok"] = false
            var reasons = proresCheck["reasons"] as? [String] ?? []
            reasons.append("transparent backdrop did not keep alpha")
            proresCheck["reasons"] = reasons
            proresCheck["ok"] = false
        }
        results.append(proresCheck)

        for (profile, tag) in [(ProResProfile.lt, "apcs"), (.standard, "apcn"), (.hq, "apch")] {
            prores.export.proresProfile = profile
            prores.finish = document.resolvedFinish
            let url = root.appendingPathComponent("export-prores-\(profile.rawValue).mov")
            try await ExportService.export(document: prores, projectDirectory: project, to: url) { _ in }
            var check = try await inspect(url: url, format: .prores, aspect: .wide,
                                          expectedDuration: 2, expectedFPS: 24, expectZoom: false)
            let info = try probeVideo(url)
            let track = try await AVURLAsset(url: url).loadTracks(withMediaType: .audio).first
            let audio = try await track?.load(.formatDescriptions).first
            if !info.contains(tag) || audio?.mediaSubType.rawValue != kAudioFormatLinearPCM {
                check["ok"] = false
                check["reasons"] = (check["reasons"] as? [String] ?? []) +
                    ["Expected ProRes \(profile.label) with PCM audio, found \(info)"]
            }
            results.append(check)
        }

        results.append(["feature": "One-pixel rules stay sharp inside a 12% margin", "ok": sharpRules()])
        let sharpPoster = root.appendingPathComponent("sharp.png")
        try writePoster(to: sharpPoster, width: 1280, height: 720)
        let sharpMovie = root.appendingPathComponent("sharp.mov")
        try runFFmpeg([
            "-y", "-loop", "1", "-i", sharpPoster.path,
            "-t", "1", "-r", "24", "-c:v", "libx264", "-pix_fmt", "yuv420p",
            sharpMovie.path
        ])
        let sampler = MediaSampler()
        var sharpCheck: [String: Any] = ["file": "sharp.mov", "format": "source", "aspect": "16:9", "ok": true]
        if let image = sampler.image(at: 0.2, url: sharpMovie), image.width != 1280 || image.height != 720 {
            sharpCheck["ok"] = false
            sharpCheck["reasons"] = ["decoded frame was \(image.width)x\(image.height), not the native 1280x720"]
        } else if sampler.image(at: 0.2, url: sharpMovie) == nil {
            sharpCheck["ok"] = false
            sharpCheck["reasons"] = ["could not decode the native source frame"]
        }
        results.append(sharpCheck)
        results.append(contentsOf: try await cursorChecks(document: document, project: project, root: root))
        results.append(contentsOf: try await matrixChecks(document: document, project: project, root: root))
        return results
    }

    static var pcm: [String: Any] { [
        AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false
    ] }

    // Feed decoded PCM through the real microphone writer without opening a device.
    static func writeNarration(project: URL) async throws -> Bool {
        let folder = project.appendingPathComponent("takes/one")
        let source = AVURLAsset(url: folder.appendingPathComponent("microphone.m4a"))
        let url = folder.appendingPathComponent("narration.m4a")
        let reader = try AVAssetReader(asset: source)
        let track = try await source.loadTracks(withMediaType: .audio)[0]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: pcm)
        reader.add(output)
        let mic = MicrophoneRecorder()
        try mic.prepareWriter(to: url, stereo: false)
        guard reader.startReading() else { throw HarnessError("Could not read synthetic voice") }
        var end = 0.12
        var livePeak: Float = 0
        while let buffer = output.copyNextSampleBuffer() {
            end += Double(CMSampleBufferGetNumSamples(buffer)) / 48_000
            mic.append(buffer, at: end)
            livePeak = max(livePeak, mic.level)
            try await Task.sleep(for: .milliseconds(5))
        }
        await mic.stop()
        let recorded = AVURLAsset(url: url)
        guard let saved = try await recorded.loadTracks(withMediaType: .audio).first else { return false }
        let range = try await saved.load(.timeRange)
        let file = try AVAudioFile(forReading: url)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 12_000) else { return false }
        try file.read(into: buffer)
        guard let samples = buffer.floatChannelData?[0],
              let onset = (0..<Int(buffer.frameLength)).first(where: { abs(samples[$0]) > 0.02 }) else { return false }
        let start = Double(onset) / file.processingFormat.sampleRate
        let peak = (0..<Int(buffer.frameLength)).reduce(Float.zero) { max($0, abs(samples[$1])) }
        return livePeak > 0.01 && mic.level == 0 && peak > 0.08 &&
            abs(start - 0.12) < 0.01 && abs(range.end.seconds - end) < 0.01
    }

    // A container with an audio track can still be missing either source.
    // Measure the independent test signals in decoded mono PCM.
    static func tones(_ asset: AVAsset, mix: AVAudioMix? = nil) async throws -> (voice: Double, mac: Double) {
        let reader = try AVAssetReader(asset: asset)
        let tracks = try await asset.loadTracks(withMediaType: .audio)
        let output = AVAssetReaderAudioMixOutput(audioTracks: tracks, audioSettings: pcm)
        output.audioMix = mix
        reader.add(output)
        guard reader.startReading() else { throw HarnessError("Could not read mix") }
        var samples = [Int16]()
        while samples.count < 38_400, let buffer = output.copyNextSampleBuffer(),
              let block = CMSampleBufferGetDataBuffer(buffer) {
            let length = CMBlockBufferGetDataLength(block)
            var chunk = [Int16](repeating: 0, count: length / 2)
            let status = chunk.withUnsafeMutableBytes {
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: $0.baseAddress!)
            }
            guard status == noErr else { throw HarnessError("Could not copy PCM") }
            samples.append(contentsOf: chunk)
        }
        reader.cancelReading()
        func amplitude(_ frequency: Double) -> Double {
            guard samples.count >= 38_400 else { return 0 }
            var x = 0.0, y = 0.0
            for i in 14_400..<38_400 {
                let angle = 2 * Double.pi * frequency * Double(i) / 48_000
                x += Double(samples[i]) * cos(angle)
                y += Double(samples[i]) * sin(angle)
            }
            return hypot(x, y) / (12_000 * 32_768)
        }
        return (amplitude(330), amplitude(440))
    }

    @MainActor
    static func narrationChecks(document: ProjectDocument, project: URL, exported: URL) async throws -> [[String: Any]] {
        var results: [[String: Any]] = []
        var player: AVPlayer?
        let model = AppModel(persistsPreferences: false) { item in
            let muted = AVPlayer(playerItem: item)
            muted.isMuted = true
            player = muted
            return muted
        }
        model.document = document
        model.projectURL = project
        model.seek(to: 0)
        let viewport = PreviewViewport(available: CGSize(width: 640, height: 360), aspect: model.document.style.aspect, displayScale: 2)
        let renderer = PreviewRenderer()
        let first = await renderer.render(PreviewRequest(model: model, viewport: viewport)!)
        model.checkpoint()
        model.selectedCameraVisible = false
        let hidden = await renderer.render(PreviewRequest(model: model, viewport: viewport)!)
        model.undo()
        results.append(["feature": "Camera visible on frame one with a previously hidden look, hide and undo",
                        "ok": first.map(magentaCorner) ?? 0 > 40 && hidden.map(magentaCorner) ?? 100 < 40 && model.selectedCameraVisible])

        guard let sound = try await ExportService.previewSoundtrack(document: document, projectDirectory: project) else {
            throw HarnessError("No editor soundtrack")
        }
        let preview = try await tones(sound.composition, mix: sound.mix)
        let final = try await tones(AVURLAsset(url: exported))
        results.append(["feature": "Both narration and Mac audio present in editor and export",
                        "ok": preview.voice > 0.02 && preview.mac > 0.02 && final.voice > 0.02 && final.mac > 0.02,
                        "preview": [preview.voice, preview.mac], "export": [final.voice, final.mac]])

        // Compare each synthetic tone to its own unedited level. This also catches
        // incorrectly replacing the clip gain with an independent source gain.
        let mixes = [("voice-only", 1.0, 0.0, 1.0), ("mac-only", 0.0, 1.0, 1.0),
                     ("balanced", 0.5, 1.0, 0.5)]
        for (name, mic, video, clip) in mixes {
            var film = document
            var finish = film.resolvedFinish
            finish.microphoneVolume = mic
            finish.videoVolume = video
            film.finish = finish
            film.timeline.clips[0].volume = clip
            guard let soundtrack = try await ExportService.previewSoundtrack(document: film, projectDirectory: project) else {
                throw HarnessError("Missing \(name) preview soundtrack")
            }
            let live = try await tones(soundtrack.composition, mix: soundtrack.mix)
            let file = exported.deletingLastPathComponent().appendingPathComponent("export-mix-\(name).mp4")
            try await ExportService.export(document: film, projectDirectory: project, to: file) { _ in }
            let saved = try await tones(AVURLAsset(url: file))
            func matches(_ level: Double, _ baseline: Double, _ gain: Double) -> Bool {
                guard baseline > 0.02 else { return false }
                return gain == 0 ? level < 0.001 : abs(level / baseline - gain * clip) < 0.06
            }
            results.append(["feature": "Independent voice and video levels in editor and export (\(name))",
                            "ok": matches(live.voice, preview.voice, mic) && matches(live.mac, preview.mac, video) &&
                                  matches(saved.voice, final.voice, mic) && matches(saved.mac, final.mac, video),
                            "preview": [live.voice, live.mac], "export": [saved.voice, saved.mac]])
        }
        var edited = document
        edited.timeline.clips[0].volume = 0
        if let silent = try await ExportService.previewSoundtrack(document: edited, projectDirectory: project) {
            let muted = try await tones(silent.composition, mix: silent.mix)
            results.append(["feature": "Clip volume mutes both sources in the editor", "ok": muted.mac < 0.001 && muted.voice < 0.001])
        }
        model.togglePlayback()
        model.seek(to: 0.4)
        model.togglePlayback()
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(25))
            if model.playhead > 0.57 { break }
        }
        let synced = player.map { abs($0.currentTime().seconds - model.playhead) < 0.1 && $0.rate > 0 } ?? false
        model.stopPlayback()
        let stopped = model.playhead
        try await Task.sleep(for: .milliseconds(80))
        results.append(["feature": "Editor cancels stale audio, seeks, follows the audio clock and pauses",
                        "ok": synced && stopped > 0.57 && model.lastError == nil && player?.rate == 0 && model.playhead == stopped])
        return results
    }


    static func matrixChecks(document: ProjectDocument, project: URL, root: URL) async throws -> [[String: Any]] {
        var results: [[String: Any]] = []
        let takeID = document.takes[0].id

        let saved = try await writeNarration(project: project)
        results.append(["feature": "Microphone writer preserves PCM duration, start offset and level", "ok": saved])
        var overlay = ProjectDocument(style: document.style, export: document.export)
        var recording = document.takes[0]
        recording.cameraFile = "takes/one/camera.mov"
        recording.microphoneFile = "takes/one/narration.m4a"
        overlay.style.webcam.visible = false
        overlay.appendRecording(recording)
        overlay.export.format = .mp4
        overlay.export.longEdge = 640
        overlay.export.fps = 24
        overlay.zooms = []
        overlay.zoomSettings.enabled = false
        overlay.style.webcam.corner = .bottomRight
        var overlayFinish = overlay.resolvedFinish
        overlayFinish.cameraStage = .overlay
        overlayFinish.cameraCutout = false
        overlay.finish = overlayFinish
        let overlayURL = root.appendingPathComponent("export-camera-overlay.mp4")
        try await ExportService.export(document: overlay, projectDirectory: project, to: overlayURL) { _ in }
        var overlayCheck = try await inspect(url: overlayURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let overlayFrames = try sampleFrames(asset: AVURLAsset(url: overlayURL), times: [0.8, 1.5])
        if overlayFrames.count != 2 || magentaCorner(overlayFrames[0]) < 40 || magentaCorner(overlayFrames[1]) >= 40 {
            overlayCheck["ok"] = false
            overlayCheck["reasons"] = ["camera overlay was missing or did not advance with the screen"]
        }
        overlayCheck["feature"] = "camera overlay"
        results.append(overlayCheck)
        results.append(contentsOf: try await narrationChecks(document: overlay, project: project, exported: overlayURL))

        var cutout = overlay
        var cutoutFinish = cutout.resolvedFinish
        cutoutFinish.cameraCutout = true
        cutout.finish = cutoutFinish
        let cutoutURL = root.appendingPathComponent("export-camera-cutout.mp4")
        try await ExportService.export(document: cutout, projectDirectory: project, to: cutoutURL) { _ in }
        var cutoutCheck = try await inspect(url: cutoutURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        cutoutCheck["feature"] = "camera cutout"
        results.append(cutoutCheck)

        var framed = document
        framed.export.format = .mp4
        framed.export.longEdge = 640
        framed.export.fps = 24
        framed.zooms = []
        framed.zoomSettings.enabled = false
        var framedFinish = framed.resolvedFinish
        framedFinish.deviceFrame = true
        framed.finish = framedFinish
        let framedURL = root.appendingPathComponent("export-device-frame.mp4")
        try await ExportService.export(document: framed, projectDirectory: project, to: framedURL) { _ in }
        var framedCheck = try await inspect(url: framedURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let plainURL = root.appendingPathComponent("export-plain.mp4")
        let framedFrames = try sampleFrames(asset: AVURLAsset(url: framedURL), times: [0.8])
        let plainFrames = try sampleFrames(asset: AVURLAsset(url: plainURL), times: [0.8])
        if let framedFrame = framedFrames.first, let plainFrame = plainFrames.first {
            let framedDark = darkPixelCount(framedFrame)
            let plainDark = darkPixelCount(plainFrame)
            if framedDark <= plainDark + 400 {
                framedCheck["ok"] = false
                framedCheck["reasons"] = ["device frame did not add a dark rim (\(framedDark) vs \(plainDark))"]
            }
        } else {
            framedCheck["ok"] = false
            framedCheck["reasons"] = ["device frame frames could not be sampled"]
        }
        framedCheck["feature"] = "device frame"
        results.append(framedCheck)

        var manual = document
        manual.export.format = .mp4
        manual.export.longEdge = 640
        manual.export.fps = 24
        manual.zoomSettings.enabled = false
        manual.zooms = [
            ZoomSegment(takeID: takeID, sourceStart: 0.2, sourceEnd: 1.6, scale: 1.9, focus: .followCursor, generated: false)
        ]
        let manualURL = root.appendingPathComponent("export-manual-zoom.mp4")
        try await ExportService.export(document: manual, projectDirectory: project, to: manualURL) { _ in }
        var manualCheck = try await inspect(url: manualURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: true)
        manualCheck["feature"] = "manual zoom"
        results.append(manualCheck)

        var trimmed = document
        trimmed.export.format = .mp4
        trimmed.export.longEdge = 640
        trimmed.export.fps = 24
        trimmed.zooms = []
        trimmed.zoomSettings.enabled = false
        if let clipID = trimmed.timeline.clips.first?.id {
            trimmed.timeline.trim(clipID: clipID, sourceEnd: 1.6, takeDuration: 2)
        }
        let trimmedURL = root.appendingPathComponent("export-trim.mp4")
        try await ExportService.export(document: trimmed, projectDirectory: project, to: trimmedURL) { _ in }
        var trimmedCheck = try await inspect(url: trimmedURL, format: .mp4, aspect: .wide, expectedDuration: 1.6, expectedFPS: 24, expectZoom: false)
        trimmedCheck["feature"] = "timeline trim"
        results.append(trimmedCheck)

        var voiced = document
        voiced.export.format = .mp4
        voiced.export.longEdge = 640
        voiced.export.fps = 24
        voiced.zooms = []
        voiced.zoomSettings.enabled = false
        var voiceFinish = voiced.resolvedFinish
        voiceFinish.cleanVoice = true
        voiced.finish = voiceFinish
        let voicedURL = root.appendingPathComponent("export-voice.mp4")
        try await ExportService.export(document: voiced, projectDirectory: project, to: voicedURL) { _ in }
        var voicedCheck = try await inspect(url: voicedURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        voicedCheck["feature"] = "voice cleanup"
        results.append(voicedCheck)

        var clipped = document
        clipped.export.format = .mp4
        clipped.export.longEdge = 640
        clipped.export.fps = 24
        clipped.export.copyToClipboard = true
        clipped.zooms = []
        clipped.zoomSettings.enabled = false
        let clippedURL = root.appendingPathComponent("export-clipboard.mp4")
        try await ExportService.export(document: clipped, projectDirectory: project, to: clippedURL) { _ in }
        var clippedCheck = try await inspect(url: clippedURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let pasted = NSPasteboard(name: .init("Pelora.Private.Test")).readObjects(forClasses: [NSURL.self], options: nil) as? [URL] ?? []
        if !pasted.contains(where: { $0.standardizedFileURL == clippedURL.standardizedFileURL }) {
            clippedCheck["ok"] = false
            clippedCheck["reasons"] = ["export did not place the file on the clipboard"]
        }
        clippedCheck["feature"] = "clipboard"
        results.append(clippedCheck)

        let recoveryFilm = root.appendingPathComponent("Recovery.pelora", isDirectory: true)
        let recoveryTake = recoveryFilm.appendingPathComponent("takes/interrupted", isDirectory: true)
        try FileManager.default.createDirectory(at: recoveryTake, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: project.appendingPathComponent("takes/one/screen.mov"), to: recoveryTake.appendingPathComponent("screen.mov"))
        try Data("{}".utf8).write(to: recoveryTake.appendingPathComponent(InterruptedTake.markerName))
        var recoveryCheck: [String: Any] = ["file": "Recovery.pelora", "feature": "crash recovery", "ok": InterruptedTake.unfinishedMovie(in: recoveryFilm) != nil]
        if recoveryCheck["ok"] as? Bool != true {
            recoveryCheck["reasons"] = ["interrupted take marker was not found"]
        }
        results.append(recoveryCheck)

        let editor = await editorChecks(document: document, project: project, root: root)
        results.append(contentsOf: editor)
        results.append(kitCheck())
        return results
    }

    static func kitCheck() -> [String: Any] {
        var reasons: [String] = []
        if KitButtonSize.default.height != 36 { reasons.append("default button height is not 36") }
        if KitButtonSize.sm.height != 32 { reasons.append("small button height is not 32") }
        if KitButtonSize.lg.height != 40 { reasons.append("large button height is not 40") }
        if KitButtonSize.default.horizontalPadding != 16 { reasons.append("default button padding is not 16") }
        if KitButtonSize.sm.horizontalPadding != 12 { reasons.append("small button padding is not 12") }
        if KitButtonSize.lg.horizontalPadding != 32 { reasons.append("large button padding is not 32") }
        if KitButtonSize.icon.height != 36 || KitButtonSize.icon.horizontalPadding != 0 || KitButtonSize.icon.fontSize != 15 {
            reasons.append("timeline icon metrics changed")
        }
        if KitTokens.radius != 8 { reasons.append("radius is not 0.5rem") }
        if KitTokens.hairline != 1 { reasons.append("border is not a 1px hairline") }
        if KitButtonSize.default.fontSize != 14 { reasons.append("default button type is not 14") }
        if KitButtonSize.sm.fontSize != 12 { reasons.append("small button type is not 12") }
        if KitButtonSize.lg.fontSize != 14 { reasons.append("large button type is not 14") }
        if KitTokens.radiusMd != 6 { reasons.append("button radius is not 6") }
        if KitTokens.radiusXl != 12 { reasons.append("card radius is not 12") }
        let variants: [KitButtonVariant] = [.default, .secondary, .outline, .ghost, .destructive]
        if variants.count != 5 { reasons.append("button variants are incomplete") }
        let badges: [KitBadgeVariant] = [.default, .secondary, .outline, .destructive]
        if badges.count != 4 { reasons.append("badge variants are incomplete") }
        var check: [String: Any] = ["file": "kit", "feature": "component kit", "ok": reasons.isEmpty]
        if !reasons.isEmpty { check["reasons"] = reasons }
        return check
    }

    private static func simulateSlowFrame() { Thread.sleep(forTimeInterval: 0.16) }

    @MainActor
    static func cameraPreviewChecks() -> [[String: Any]] {
        // No device inputs, authorization requests or running sessions.
        let camera = WebcamRecorder()
        let layer = camera.makePreview(mirrored: true)
        let empty = layer.session?.inputs.isEmpty == true && layer.session?.isRunning == false
        layer.session = nil
        let screen = CGRect(x: -1440, y: 24, width: 1440, height: 876)
        let initial = LiveCameraPanel.frame(in: screen, previous: nil)
        let moved = LiveCameraPanel.frame(in: screen, previous: CGPoint(x: -850, y: 200))
        let restored = LiveCameraPanel.frame(in: screen, previous: CGPoint(x: 3000, y: -300))
        let editor = AppModel(persistsPreferences: false)
        let inactive = !editor.canShowCameraPreview && editor.capture.makeCameraPreview(mirrored: true) == nil
        let chart = makePoster(width: 320, height: 180)
        let crop = chart.map { FrameComposer.cameraImageRect($0, filling: initial) } ?? .zero
        return [
            ["feature": "Live preview layer detaches without starting a camera",
             "ok": empty && layer.session == nil && layer.videoGravity == .resizeAspectFill && inactive],
            ["feature": "Camera starts in the corner and stays on screen after a display change",
             "ok": initial.maxX == screen.maxX - 24 && initial.minY == screen.minY + 24 &&
                 moved.origin == CGPoint(x: -850, y: 200) && screen.contains(restored)],
            ["feature": "Camera crop preserves the source aspect ratio and stays centered",
             "ok": abs(crop.midX - initial.midX) < 0.001 && abs(crop.midY - initial.midY) < 0.001 &&
                 abs(crop.height - initial.height) < 0.001 && abs(crop.width / crop.height - 16.0 / 9) < 0.001]
        ]
    }

    @MainActor
    static func motionPlaybackChecks(document: ProjectDocument, project: URL) async -> [[String: Any]] {
        let model = AppModel(persistsPreferences: false)
        model.document = document
        model.projectURL = project
        model.document.style = StageStyle()
        model.document.zooms = []
        model.document.takes[0].cursor = CursorTrack()
        model.isPlaying = true
        let viewport = PreviewViewport(available: CGSize(width: 818, height: 460), aspect: model.document.style.aspect, displayScale: 2)
        let renderer = PreviewRenderer()
        var checks: [[String: Any]] = []

        func frame(_ time: Double) async -> CGImage? {
            model.playhead = time
            guard let request = PreviewRequest(model: model, viewport: viewport) else { return nil }
            return await renderer.render(request)
        }

        // The left border covers the full height, including the moving grass.
        // Compare it separately from the recording. Allow one level of GPU
        // rounding in the blurred output when comparing identical phases.
        func margin(_ time: Double) async -> [UInt8]? {
            guard let image = await frame(time), image.width == 1636, image.height == 920,
                  let strip = image.cropping(to: CGRect(x: 0, y: 0, width: 64, height: image.height)) else { return nil }
            return rgba(strip)
        }

        for preset in [MotionPreset.drift, .symbols, .night, .aurora, .contours, .eclipse] {
            model.document.style.background = BackgroundStyle(kind: .motion, motion: MotionBackground(preset: preset))
            model.finish.backgroundBlur = preset == .night ? 0.55 : 0
            let name = "\(preset) playback, backward seek and zero speed"
            guard let first = await margin(0) else {
                checks.append(["feature": name, "ok": false, "reasons": ["Missing first frame"]])
                continue
            }
            func changes(_ pixels: [UInt8]?) -> Int {
                guard let pixels, pixels.count == first.count else { return -1 }
                return zip(first, pixels).reduce(0) { count, pair in
                    count + (abs(Int(pair.0) - Int(pair.1)) > 1 ? 1 : 0)
                }
            }
            var continuous = true
            for tick in 1...12 {
                if await frame(Double(tick) / 60) == nil { continuous = false }
            }
            let later = changes(await margin(1))
            let replay = changes(await margin(0))
            model.document.style.background.motion?.speed = 0
            let still = changes(await margin(1))
            checks.append(["feature": name, "movingChannels": later, "seekDifferences": replay,
                           "stillDifferences": still, "ok": continuous && later > 300 && replay == 0 && still == 0])
        }

        // The synthetic take is red only at the top left. A flipped crop, stale
        // buffer or missing screen layer must fail even if the background moves.
        model.finish.crop = Rect2(x: 0.05, y: 0.05, width: 0.4, height: 0.4)
        let playing = await frame(0.25)
        model.isPlaying = false
        let paused = await frame(0.25)
        checks.append(["feature": "Cropped decoder surface and paused frame show the same subject",
                       "ok": playing?.width == 1636 && paused?.width == 1636 &&
                           playing.map(looksZoomedTowardTopLeft) == true && paused.map(looksZoomedTowardTopLeft) == true])

        // Changing monitors or enlarging an already paused editor must request
        // a new image without relying on a playhead tick to trigger a refresh.
        let regular = PreviewViewport(available: viewport.frame.size, aspect: .wide, displayScale: 1)
        let expanded = PreviewViewport(available: CGSize(width: 1280, height: 720), aspect: .wide, displayScale: 2)
        let first = PreviewRequest(model: model, viewport: regular)!
        let second = PreviewRequest(model: model, viewport: viewport)!
        let third = PreviewRequest(model: model, viewport: expanded)!
        let regularImage = await renderer.render(first)
        let expandedImage = await renderer.render(third)
        model.isPlaying = true
        let active = PreviewRequest(model: model, viewport: expanded)!
        let activeImage = await renderer.render(active)
        checks.append(["feature": "Paused preview follows the display and window size at a fixed playhead",
                       "ok": first != second && second != third && third != active &&
                           first.time == third.time && regularImage?.width == 818 && regularImage?.height == 460 &&
                           expandedImage?.width == 2560 && expandedImage?.height == 1440 &&
                           activeImage?.width == 1920 && activeImage?.height == 1080])
        // Continuously resize during playback, then pause at a larger size.
        // The visible image must make progress before the drag finishes.
        let frames = StageFrames()
        var seen = Set<Int>()
        for tick in 0..<90 {
            model.playhead = 0.25 + Double(tick) / 240
            let resizing = PreviewViewport(available: CGSize(width: 640 + tick * 4, height: 640),
                                           aspect: .wide, displayScale: 1)
            frames.submit(PreviewRequest(model: model, viewport: resizing))
            try? await Task.sleep(for: .milliseconds(5))
            if let image = frames.image { seen.insert(image.width) }
        }
        model.isPlaying = false
        frames.submit(PreviewRequest(model: model, viewport: expanded))
        for _ in 0..<200 where frames.image?.width != 2560 {
            try? await Task.sleep(for: .milliseconds(10))
        }
        checks.append(["feature": "Live panel resize advances playback and restores full detail on pause",
                       "sizes": seen.count,
                       "ok": seen.count > 1 && frames.image?.width == 2560 && frames.image?.height == 1440])
        return checks
    }

    @MainActor
    static func previewChecks(document: ProjectDocument, project: URL) async -> [[String: Any]] {
        let model = AppModel(persistsPreferences: false)
        model.document = document
        model.projectURL = project
        let viewport = PreviewViewport(available: CGSize(width: 640, height: 360), aspect: model.document.style.aspect, displayScale: 2)
        let renderer = PreviewRenderer()
        var results: [[String: Any]] = []
        var probes = 0
        let detected = await PermissionCenter.waitForScreenGrant(attempts: 5, interval: .zero) {
            probes += 1
            return probes == 3
        }
        let timedOut = await PermissionCenter.waitForScreenGrant(attempts: 2, interval: .zero) { false }
        results.append(["feature": "Detect a grant while Settings stays open, stop on denial or timeout",
                        "ok": detected && probes == 3 && !timedOut])
        let userDenied = NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.userDeclined.rawValue)
        let unrelated = NSError(domain: "PeloraHarness", code: userDenied.code)
        results.append(["feature": "Screen access can recover after stale preflight", "ok":
            ScreenAccess.denied.shouldQuery(force: true, preflight: false) &&
            ScreenAccess.ready.shouldQuery(force: false, preflight: false) &&
            !ScreenAccess.unchecked.shouldQuery(force: false, preflight: false) &&
            ScreenAccess.discovered(displays: 1) == .ready])
        results.append(["feature": "Source failures are distinct from permission denials", "ok":
            ScreenAccess.failure(userDenied) == .denied && ScreenAccess.failure(unrelated) != .denied &&
            ScreenAccess.discovered(displays: 0) != .ready && ScreenAccess.discovered(displays: 0) != .denied])
        var sampled = true
        for time in [0, 0.033, 0.067, 1.8, 0.25, document.timeline.outputDuration] {
            model.playhead = time
            guard let request = PreviewRequest(model: model, viewport: viewport),
                  let frame = await renderer.render(request), frame.width == 1280 else {
                sampled = false
                break
            }
        }
        results.append(["feature": "Sequential preview and seeking", "ok": sampled])

        // Reproduce an older take with just the initial pointer location.
        model.document.zooms = []
        model.document.takes[0].cursor = CursorTrack(samples: Array(document.takes[0].cursor.samples.prefix(1)))
        model.playhead = 0.3
        let orphan = await renderer.render(PreviewRequest(model: model, viewport: viewport)!)
        model.document.takes[0].cursor = CursorTrack()
        let clean = await renderer.render(PreviewRequest(model: model, viewport: viewport)!)
        model.document = document
        model.document.zooms = []
        let moving = await renderer.render(PreviewRequest(model: model, viewport: viewport)!)
        let same = orphan.map(rgba) == clean.map(rgba)
        results.append(["feature": "No phantom pointer when tracking is missing",
                        "ok": same && clean != nil && moving != nil && moving.map(rgba) != clean.map(rgba)])

        model.playhead = 0
        model.projectURL = nil // Exercise the silent timer fallback.
        let start = ProcessInfo.processInfo.systemUptime
        model.togglePlayback()
        // Keep the main actor occupied for several frame intervals.
        simulateSlowFrame()
        try? await Task.sleep(nanoseconds: 160_000_000)
        model.stopPlayback()
        let actual = ProcessInfo.processInfo.systemUptime - start
        results.append(["feature": "Playback catches up after a delayed tick",
                        "ok": abs(model.playhead - actual) < 0.10])
        return results
    }

    @MainActor
    static func timelineControls(document: ProjectDocument) -> [[String: Any]] {
        let editor = AppModel(persistsPreferences: false)
        editor.document = document
        var results: [[String: Any]] = []
        func check(_ name: String, _ pass: Bool) {
            results.append(["feature": name, "ok": pass])
        }
        let first = document.timeline.clips[0].id
        editor.showsInspector = false
        editor.selectClip(first)
        check("Choosing a clip restores its inspector", editor.showsInspector && editor.inspector == .clip)
        editor.showsInspector = false
        editor.selectClip(first)
        check("Reselecting a clip restores its hidden inspector", editor.showsInspector)
        check("Single clip has no move or split at zero", !editor.canMoveClip(by: -1) && !editor.canMoveClip(by: 1) && !editor.canSplit)
        editor.moveSelectedClip(by: 1)
        editor.splitAtPlayhead()
        check("Unavailable operations do not consume undo", !editor.canUndo)
        editor.seek(to: 0.5)
        editor.splitAtPlayhead()
        let second = editor.selectedClipID!
        check("Split selects right clip at boundary", editor.selectedClipIndex == 1 && editor.canMoveClip(by: -1) && !editor.canMoveClip(by: 1))
        editor.seek(to: 1)
        editor.moveSelectedClip(by: -1)
        check("Reorder keeps the source moment", editor.selectedClipIndex == 0 && editor.playhead == 0.5 &&
              editor.document.timeline.locate(outputTime: editor.playhead)?.sourceTime == 1)
        editor.undo()
        check("Undo restores selected split and playhead", editor.selectedClipID == second && editor.selectedClipIndex == 1 && editor.playhead == 1)
        editor.redo()
        check("Redo restores moved clip and playhead", editor.selectedClipIndex == 0 && editor.playhead == 0.5)
        editor.setSelectedSpeed(2)
        check("Speed edit stays on source frame", editor.playhead == 0.25)
        editor.trimSelected(sourceEnd: 1.75)
        check("Trim preview stays inside selected clip", editor.document.timeline.locate(outputTime: editor.playhead)?.clip.id == second)
        editor.selectClip(first)
        editor.addManualZoom()
        let zoom = editor.selectedZoomID!
        let automatic = editor.document.zooms.first { $0.generated }!
        check("New manual zoom opens on a visible frame", editor.inspector == .zoom && editor.playhead > 0.625 && editor.playhead < 1.125)
        editor.setZoomFocus(.followCursor, id: zoom)
        editor.setAutomaticFocus(.pinned)
        check("Camera mode applies only to automatic segments", editor.document.zooms.first { $0.id == zoom }?.focus == .followCursor &&
              editor.document.zooms.first { $0.id == automatic.id }?.focus == .pinned)
        editor.deleteSelectedClip()
        check("Deleting selects a surviving clip", editor.selectedClipID == second && editor.selectedZoomID == nil)
        editor.deleteSelectedClip()
        check("Empty timeline disables editing", editor.selectedClipID == nil && !editor.canSplit && !editor.canAddZoom && editor.playhead == 0)
        editor.undo()
        check("Undo restores removed final clip", editor.selectedClipID == second && editor.document.timeline.clips.count == 1)
        editor.undo()
        let clips = editor.document.timeline.clips
        guard clips.count == 2 else { return results + [["feature": "Restore both clips", "ok": false]] }
        editor.copyClipSettings(clips[0])
        editor.pasteClipSettings(to: clips[1].id)
        check("Copy clip settings keeps cuts and identity", editor.document.timeline.clips[1].id == clips[1].id &&
              editor.document.timeline.clips[1].sourceStart == clips[1].sourceStart &&
              editor.document.timeline.clips[1].speed == clips[0].speed)
        editor.undo()
        check("Paste clip settings undoes in one step", editor.document.timeline.clips == clips)
        editor.applySpeedToAll(clips[0])
        check("Apply speed to all", editor.document.timeline.clips.allSatisfy { $0.speed == clips[0].speed })
        editor.undo()
        editor.seek(to: 0)
        editor.stepFrame(1)
        check("One frame at output rate", abs(editor.playhead - 1 / Double(editor.document.export.fps)) < 0.00001)
        editor.zoomTimeline(to: 4)
        check("Timeline zoom leaves the film’s zooms intact", editor.viewport.scale == 4 && editor.document.zooms.count == 2)
        editor.document.zooms = []
        editor.copyZoom(automatic)
        editor.pasteZoom()
        let copy = editor.document.zooms.first
        check("Paste creates a bounded manual zoom", copy?.generated == false && copy?.id != automatic.id &&
              copy?.scale == automatic.scale && (copy?.sourceEnd ?? 100) <= clips[0].sourceEnd)
        editor.pasteZoom()
        check("Overlapping zoom paste is blocked", editor.document.zooms.count == 1)
        editor.applyZoomScaleToAll(ZoomSegment(takeID: automatic.takeID, sourceStart: 0, sourceEnd: 1, scale: 2.35))
        check("Scale all keeps timing", editor.document.zooms.first?.scale == 2.35 &&
              editor.document.zooms.first?.sourceStart == copy?.sourceStart)
        return results
    }


    @MainActor
    static func editorChecks(document: ProjectDocument, project: URL, root: URL) -> [[String: Any]] {
        var results = timelineControls(document: document)
        let model = AppModel(persistsPreferences: false)
        model.document = document
        model.projectURL = project
        model.checkpoint()
        model.document.name = "Edited film"
        model.undo()
        var undoCheck: [String: Any] = ["file": "undo", "feature": "undo redo", "ok": model.document.name == document.name]
        model.redo()
        if model.document.name != "Edited film" {
            undoCheck["ok"] = false
        }
        if undoCheck["ok"] as? Bool != true {
            undoCheck["reasons"] = ["undo or redo did not restore the film name"]
        }
        results.append(undoCheck)

        let opened = root.appendingPathComponent("Recent.pelora", isDirectory: true)
        try? FileManager.default.removeItem(at: opened)
        try? FileManager.default.createDirectory(at: opened, withIntermediateDirectories: true)
        var recentDoc = document
        recentDoc.name = "Recent film"
        try? ProjectPackage.write(recentDoc, to: opened)
        model.openRecent(opened)
        var recentCheck: [String: Any] = ["file": "Recent.pelora", "feature": "open recent", "ok": model.document.name == "Recent film"]
        if recentCheck["ok"] as? Bool != true {
            recentCheck["reasons"] = ["opening a recent film did not load it"]
        }
        results.append(recentCheck)

        do {
            try model.save()
            let reloaded = try ProjectPackage.read(from: opened)
            var saveCheck: [String: Any] = ["file": "Recent.pelora", "feature": "save load", "ok": reloaded.name == "Recent film" && reloaded.takes.count == document.takes.count]
            if saveCheck["ok"] as? Bool != true {
                saveCheck["reasons"] = ["save and load lost the film"]
            }
            results.append(saveCheck)
        } catch {
            results.append(["file": "Recent.pelora", "feature": "save load", "ok": false, "reasons": [error.localizedDescription]])
        }
        return results
    }

    static func magentaCorner(_ image: CGImage) -> Int {
        let pixels = rgba(image)
        let w = image.width
        let h = image.height
        var best = 0
        let bands = [
            (0, h / 3, 0, w / 3),
            (0, h / 3, w * 2 / 3, w),
            (h * 2 / 3, h, 0, w / 3),
            (h * 2 / 3, h, w * 2 / 3, w)
        ]
        for band in bands {
            var count = 0
            for y in band.0..<band.1 {
                for x in band.2..<band.3 {
                    let i = (y * w + x) * 4
                    let r = Int(pixels[i])
                    let g = Int(pixels[i + 1])
                    let b = Int(pixels[i + 2])
                    if r > 140 && b > 120 && g < 110 { count += 1 }
                }
            }
            best = max(best, count)
        }
        return best
    }

    static func darkPixelCount(_ image: CGImage) -> Int {
        let pixels = rgba(image)
        var count = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let luma = (Int(pixels[i]) + Int(pixels[i + 1]) + Int(pixels[i + 2])) / 3
            // H.264 lifts the near-black device rim, so the check uses a lifted threshold.
            if luma < 70 { count += 1 }
        }
        return count
    }

    static func cursorChecks(document: ProjectDocument, project: URL, root: URL) async throws -> [[String: Any]] {
        var results: [[String: Any]] = []
        for glyph in CursorGlyph.allCases {
            var look = document
            look.export.format = .mp4
            look.export.longEdge = 640
            look.export.fps = 24
            look.zooms = []
            look.zoomSettings.enabled = false
            look.cursorStyle.hideWhenIdle = false
            look.cursorStyle.size = 2.0
            var finish = look.resolvedFinish
            finish.cursorGlyph = glyph
            finish.cursorShadow = true
            finish.autoCursorKind = false
            look.finish = finish
            let url = root.appendingPathComponent("export-cursor-\(glyph.rawValue).mp4")
            try await ExportService.export(document: look, projectDirectory: project, to: url) { _ in }
            var check = try await inspect(url: url, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
            let frames = try sampleFrames(asset: AVURLAsset(url: url), times: [0.7])
            if let frame = frames.first, !containsPointer(frame) && glyph != .outlineArrow && glyph != .ring {
                check["ok"] = false
                check["reasons"] = ["\(glyph.label) pointer pixels were missing"]
            } else if let frame = frames.first, (glyph == .outlineArrow || glyph == .ring), !containsDarkPointer(frame) {
                check["ok"] = false
                check["reasons"] = ["\(glyph.label) outline pixels were missing"]
            }
            check["file"] = url.lastPathComponent
            results.append(check)
        }

        for mark in ClickMark.allCases {
            var look = document
            look.export.format = .mp4
            look.export.longEdge = 640
            look.export.fps = 24
            look.zooms = []
            look.zoomSettings.enabled = false
            look.cursorStyle.clickHighlight = true
            look.cursorStyle.clickDuration = 0.5
            var finish = look.resolvedFinish
            finish.clickMark = mark
            finish.clickScale = 1.8
            finish.clickTint = RGBAColor(r: 0.77, g: 0.42, b: 0.23)
            look.finish = finish
            let url = root.appendingPathComponent("export-click-\(mark.rawValue).mp4")
            try await ExportService.export(document: look, projectDirectory: project, to: url) { _ in }
            var check = try await inspect(url: url, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
            let frames = try sampleFrames(asset: AVURLAsset(url: url), times: [0.78])
            if let frame = frames.first, clayCount(frame) < 12 {
                check["ok"] = false
                check["reasons"] = ["\(mark.label) click pixels were missing"]
            }
            check["file"] = url.lastPathComponent
            results.append(check)
        }

        var spotlight = document
        spotlight.export.format = .mp4
        spotlight.export.longEdge = 640
        spotlight.export.fps = 24
        spotlight.zooms = []
        spotlight.zoomSettings.enabled = false
        var spotFinish = spotlight.resolvedFinish
        spotFinish.cursorSpotlight = true
        spotFinish.spotlightRadius = 0.18
        spotlight.finish = spotFinish
        let spotURL = root.appendingPathComponent("export-cursor-spotlight.mp4")
        try await ExportService.export(document: spotlight, projectDirectory: project, to: spotURL) { _ in }
        var spotCheck = try await inspect(url: spotURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let plainURL = root.appendingPathComponent("export-plain.mp4")
        let spotFrames = try sampleFrames(asset: AVURLAsset(url: spotURL), times: [0.7])
        let plainFrames = try sampleFrames(asset: AVURLAsset(url: plainURL), times: [0.7])
        if let spot = spotFrames.first, let plain = plainFrames.first, farContentLuma(spot) >= farContentLuma(plain) - 12 {
            spotCheck["ok"] = false
            spotCheck["reasons"] = ["cursor spotlight did not dim the picture away from the pointer"]
        }
        results.append(spotCheck)

        var typed = document
        typed.export.format = .mp4
        typed.export.longEdge = 640
        typed.export.fps = 24
        typed.zooms = []
        typed.zoomSettings.enabled = false
        typed.takes[0].cursor.samples = typed.takes[0].cursor.samples.map {
            CursorSample(time: $0.time, position: $0.position, leftDown: $0.leftDown, rightDown: $0.rightDown, kind: .ibeam)
        }
        var typedFinish = typed.resolvedFinish
        typedFinish.autoCursorKind = true
        typed.finish = typedFinish
        let typedURL = root.appendingPathComponent("export-cursor-ibeam.mp4")
        try await ExportService.export(document: typed, projectDirectory: project, to: typedURL) { _ in }
        var typedCheck = try await inspect(url: typedURL, format: .mp4, aspect: .wide, expectedDuration: 2, expectedFPS: 24, expectZoom: false)
        let typedFrames = try sampleFrames(asset: AVURLAsset(url: typedURL), times: [0.7])
        if let frame = typedFrames.first, !containsPointer(frame) {
            typedCheck["ok"] = false
            typedCheck["reasons"] = ["recorded I-beam pointer was missing"]
        }
        results.append(typedCheck)
        return results
    }

    static func containsDarkPointer(_ image: CGImage) -> Bool {
        let pixels = rgba(image)
        let w = image.width
        let h = image.height
        var dark = 0
        for y in (h / 2)..<(h - h / 12) {
            for x in (w / 12)..<(w / 2) {
                let i = (y * w + x) * 4
                let luma = (Int(pixels[i]) + Int(pixels[i + 1]) + Int(pixels[i + 2])) / 3
                if luma < 90 {
                    dark += 1
                }
            }
        }
        return dark > 8
    }

    static func farContentLuma(_ image: CGImage) -> Int {
        let pixels = rgba(image)
        let w = image.width
        let h = image.height
        // rgba() keeps the visual top in the high rows. Sample the visual lower-right of the take.
        let x = w * 3 / 4
        let y = h / 4
        let i = (y * w + x) * 4
        return (Int(pixels[i]) + Int(pixels[i + 1]) + Int(pixels[i + 2])) / 3
    }

    enum SampleRegion { case right, bottom }

    static func containsLoupeRing(_ image: CGImage) -> Bool {
        let pixels = rgba(image)
        let w = image.width
        let h = image.height
        var white = 0
        // rgba() stores the visual top in the high rows. The pointer sits in the visual top-left.
        for y in (h / 2)..<(h - h / 12) {
            for x in (w / 12)..<(w / 2) {
                let i = (y * w + x) * 4
                if pixels[i] > 230 && pixels[i + 1] > 230 && pixels[i + 2] > 230 {
                    white += 1
                }
            }
        }
        return white > 40
    }

    static func midtoneCount(_ image: CGImage) -> Int {
        let pixels = rgba(image)
        let w = image.width
        let h = image.height
        var count = 0
        for y in (h / 3)..<(h * 2 / 3) {
            for x in (w * 2 / 5)..<(w * 3 / 5) {
                let i = (y * w + x) * 4
                let r = Int(pixels[i])
                let g = Int(pixels[i + 1])
                let b = Int(pixels[i + 2])
                let spread = max(r, g, b) - min(r, g, b)
                if spread < 70 && r > 40 && r < 210 { count += 1 }
            }
        }
        return count
    }

    static func clayCount(_ image: CGImage) -> Int {
        let pixels = rgba(image)
        var count = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Int(pixels[i])
            let g = Int(pixels[i + 1])
            let b = Int(pixels[i + 2])
            if r > 140 && g > 60 && g < 160 && b < 110 && r > g && g > b { count += 1 }
        }
        return count
    }

    static func containsShortcutKeycaps(_ image: CGImage) -> Bool {
        let pixels = rgba(image)
        let w = image.width
        var dark = 0
        var bright = 0
        // rgba() stores the visual bottom in the low rows, where the keycaps sit.
        for y in 16..<90 {
            for x in (w / 3)..<(w * 2 / 3) {
                let i = (y * w + x) * 4
                let r = Int(pixels[i])
                let g = Int(pixels[i + 1])
                let b = Int(pixels[i + 2])
                if r < 90 && g < 90 && b < 90 { dark += 1 }
                if r > 220 && g > 220 && b > 220 { bright += 1 }
            }
        }
        return dark > 40 && bright > 20
    }

    static func magentaCount(_ image: CGImage, region: SampleRegion) -> Int {
        let pixels = rgba(image)
        let w = image.width
        let h = image.height
        var count = 0
        // rgba() flips the image. Row zero here is the bottom of the film.
        let y0 = region == .bottom ? 8 : (h / 4)
        let y1 = region == .bottom ? (h / 3) : (h * 3 / 4)
        let x0 = region == .right ? (w * 2 / 3) : (w / 4)
        let x1 = region == .right ? (w - 8) : (w * 3 / 4)
        for y in y0..<y1 {
            for x in x0..<x1 {
                let i = (y * w + x) * 4
                let r = Int(pixels[i])
                let g = Int(pixels[i + 1])
                let b = Int(pixels[i + 2])
                if r > 140 && b > 120 && g < 110 { count += 1 }
            }
        }
        return count
    }

    static func cornerAlpha(_ image: CGImage) -> Int {
        let pixels = rgba(image)
        return Int(pixels[3])
    }

    static func loadPNG(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    static func probeVideo(_ url: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PELORA_FFPROBE"] ?? "/opt/homebrew/bin/ffprobe")
        process.arguments = ["-v", "error", "-select_streams", "v:0", "-show_entries", "stream=codec_name,profile,pix_fmt,codec_tag_string", "-of", "csv=p=0", url.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    }

    static func writeSolid(to url: URL, width: Int, height: Int, red: CGFloat, green: CGFloat, blue: CGFloat) throws {
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw HarnessError("could not draw the camera poster") }
        ctx.setFillColor(CGColor(red: red, green: green, blue: blue, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            throw HarnessError("could not write the camera poster")
        }
        CGImageDestinationAddImage(dest, image, nil)
        if !CGImageDestinationFinalize(dest) {
            throw HarnessError("could not finish the camera poster")
        }
    }

    static func leftHalfIsWarm(_ image: CGImage) -> Bool {
        let pixels = rgba(image)
        let w = image.width
        let h = image.height
        var warm = 0
        var cool = 0
        for y in (h / 4)..<(h * 3 / 4) {
            for x in (w / 5)..<(w * 2 / 5) {
                let i = (y * w + x) * 4
                let r = Int(pixels[i])
                let g = Int(pixels[i + 1])
                let b = Int(pixels[i + 2])
                if r > 120 && r > b + 20 { warm += 1 }
                if b > 140 && b > r + 20 { cool += 1 }
                _ = g
            }
        }
        return warm + cool > 40
    }

    static func containsBrightCaption(_ image: CGImage) -> Bool {
        let pixels = rgba(image)
        let w = image.width
        let h = image.height
        var bright = 0
        for y in 0..<h {
            for x in (w / 4)..<(w * 3 / 4) {
                let i = (y * w + x) * 4
                if pixels[i] > 220 && pixels[i + 1] > 220 && pixels[i + 2] > 220 { bright += 1 }
            }
        }
        return bright > 80
    }

    static func pointerCenter(_ image: CGImage) -> CGPoint? {
        let pixels = rgba(image)
        let w = image.width
        var sumX = 0
        var sumY = 0
        var count = 0
        for y in 0..<image.height {
            for x in 0..<w {
                let i = (y * w + x) * 4
                if pixels[i] > 230 && pixels[i + 1] > 230 && pixels[i + 2] > 230 {
                    sumX += x
                    sumY += y
                    count += 1
                }
            }
        }
        guard count > 8 else { return nil }
        return CGPoint(x: sumX / count, y: sumY / count)
    }

    static func inspect(
        url: URL,
        format: ExportFormat,
        aspect: AspectPreset,
        expectedDuration: Double,
        expectedFPS: Int,
        expectZoom: Bool = true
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
            let lastSample = max(0.05, duration - 0.08)
            frames = try sampleFrames(asset: asset, times: [min(0.15, lastSample), min(0.75, lastSample), min(1.4, lastSample)])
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
            if expectZoom && !looksZoomedTowardTopLeft(zoomed) {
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

    static func sampleFrames(asset: AVAsset, times: [Double], exact: Bool = false) throws -> [CGImage] {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = exact ? .zero : CMTime(seconds: 0.05, preferredTimescale: 600)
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
        return white > 12 || containsDarkPointer(image)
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

    static func sharpRules() -> Bool {
        // A 12% margin leaves 699.2 pixels vertically. The nearest fitted
        // image is 1243 × 699. A half-pixel offset blurs these lines to gray.
        let w = 1243, h = 699
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))
        context.setFillColor(gray: 0, alpha: 1)
        for x in stride(from: 0, to: w, by: 2) {
            context.fill(CGRect(x: x, y: 0, width: 1, height: h))
        }
        var film = ProjectDocument(name: "Fine lines")
        film.appendTake(Take(name: "Rules", duration: 1, pixelWidth: w, pixelHeight: h, screenFile: "rules.mov"))
        film.style = StageStyle(padding: 0.12)
        guard let rules = context.makeImage(),
              let image = FrameComposer.render(screen: .image(rules), camera: nil, document: film,
                                               outputTime: 0, canvas: CGSize(width: 1636, height: 920)),
              let row = image.cropping(to: CGRect(x: 700, y: 460, width: 200, height: 1)) else { return false }
        let pixels = rgba(row)
        return stride(from: 4, to: pixels.count, by: 4).allSatisfy {
            abs(Int(pixels[$0]) - Int(pixels[$0 - 4])) > 240
        }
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
        process.executableURL = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PELORA_FFMPEG"] ?? "/opt/homebrew/bin/ffmpeg")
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
