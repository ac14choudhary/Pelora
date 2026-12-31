import AppKit
import PeloraCore
import SwiftUI

struct StagePreview: View {
    @Bindable var model: AppModel
    @State private var previewState = StageFrames()
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            let viewport = PreviewViewport(available: proxy.size, aspect: model.document.style.aspect,
                                           displayScale: displayScale)
            ZStack {
                PeloraTheme.paper
                preview(in: viewport.frame.size)
                    .position(x: viewport.frame.midX, y: viewport.frame.midY)
                    .onChange(of: PreviewRequest(model: model, viewport: viewport), initial: true) { _, request in
                        previewState.submit(request)
                    }
            }
        }
        .padding(16)
        .onDisappear { previewState.submit(nil) }
    }

    @ViewBuilder
    private func preview(in canvas: CGSize) -> some View {
        ZStack {
            if let image = previewState.image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: canvas.width, height: canvas.height)
                    .overlay {
                        if model.finish.socialGuide {
                            CompositionGuide(guide: model.document.style.framingGuide ?? .standard)
                                .allowsHitTesting(false)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: PeloraTheme.radiusLarge, style: .continuous))
                    .contextMenu {
                        Button("Copy this frame", systemImage: "doc.on.doc") { model.copyCurrentFrame() }
                            .disabled(!model.canExport)
                        Button("Quick export…", systemImage: "square.and.arrow.up") {
                            Task { await model.exportFilm() }
                        }.disabled(!model.canExport)
                    }
                    .shadow(color: .black.opacity(0.12), radius: 18, y: 8)
            } else if previewState.loading {
                ProgressView().controlSize(.small)
            } else {
                KitCard {
                    VStack(spacing: 8) {
                        Text("The stage is empty")
                            .font(PeloraTheme.title)
                            .foregroundStyle(PeloraTheme.ink)
                        Text("Start a take. Pelora frames it after you stop.")
                            .font(PeloraTheme.body)
                            .foregroundStyle(PeloraTheme.mute)
                        Button("Record Screen") { model.presentRecorder() }
                            .buttonStyle(PeloraButtonStyle(kind: .primary))
                            .accessibilityLabel("Record Screen")
                    }
                    .frame(width: canvas.width, height: canvas.height)
                }
            }
        }
    }
}

/// Editor-only. The media renderer is also used for frame copies and export.
private struct CompositionGuide: View {
    let guide: FramingGuide

    var body: some View {
        Canvas { context, size in
            let inset = guide.safeArea
            let safe = CGRect(x: size.width * inset.x, y: size.height * inset.y,
                              width: size.width * inset.width, height: size.height * inset.height)
            var overlay = Path(CGRect(origin: .zero, size: size))
            overlay.addRect(safe)
            context.fill(overlay, with: .color(.black.opacity(0.35)), style: FillStyle(eoFill: true))
            context.stroke(Path(safe), with: .color(.white.opacity(0.95)), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        .accessibilityLabel("Safe area for " + guide.rawValue)
    }
}

struct PreviewRequest: Equatable, Sendable {
    let document: ProjectDocument
    let directory: URL
    let time: Double
    let playing: Bool
    var canvas: CGSize

    @MainActor init?(model: AppModel, viewport: PreviewViewport) {
        guard let url = model.projectURL, !model.document.timeline.clips.isEmpty else { return nil }
        canvas = viewport.renderSize(playing: model.isPlaying)
        guard canvas.width >= 2, canvas.height >= 2 else { return nil }
        document = model.document
        directory = url
        time = model.playhead
        playing = model.isPlaying
    }
}

actor PreviewRenderer {
    private var sampler = MediaSampler(nativeVideo: true)
    private let motion = MotionPreview()
    private var project: URL?

    func render(_ request: PreviewRequest) async -> CGImage? {
        if project != request.directory {
            sampler = MediaSampler(nativeVideo: true)
            motion.endPlayback()
            project = request.directory
            // Start the one-time shader compilation before the first switch to motion.
            DispatchQueue.global(qos: .utility).async { _ = LabBackgroundRenderer.shared }
        }
        guard let moment = request.document.timeline.locate(outputTime: request.time),
              let take = request.document.take(id: moment.clip.takeID) else { return nil }
        let doc = request.document
        let canvas = request.canvas
        let background = doc.style.background
        let finish = doc.resolvedFinish
        let animate = request.playing && background.kind == .motion &&
            !(finish.transparentBackdrop && doc.export.format == .prores && doc.export.proresProfile.keepsAlpha)
        if animate {
            motion.prepare(background.motion ?? MotionBackground(), time: request.time, size: canvas,
                           blur: FrameComposer.backgroundBlurRadius(document: doc, canvas: canvas))
        } else {
            motion.endPlayback()
        }
        let screenURL = request.directory.appendingPathComponent(take.screenFile)
        await sampler.prepare(screenURL)
        if doc.showsCamera(for: take, atOutputTime: request.time), let camera = take.cameraFile {
            await sampler.prepare(request.directory.appendingPathComponent(camera))
        }
        return autoreleasepool {
            // Sample the same native decoder surface when paused and playing.
            let buffer = !finish.focusGlass
                ? sampler.videoBuffer(at: moment.sourceTime, url: screenURL) : nil
            return ExportService.renderFrame(
                document: doc, projectDirectory: request.directory, time: request.time,
                canvas: canvas, sampler: sampler, playbackBuffer: buffer,
                motionPreview: animate ? motion : nil
            )
        }
    }
}

/// Keep one render in flight and only the newest waiting request. Slow effects
/// may drop preview frames, but never queue a backlog or delay the playhead.
@MainActor @Observable
final class StageFrames {
    private(set) var image: CGImage?
    private(set) var loading = false
    @ObservationIgnored private let renderer = PreviewRenderer()
    @ObservationIgnored private var pending: PreviewRequest?
    @ObservationIgnored private var running = false
    @ObservationIgnored private var resolution = PlaybackResolution()
    @ObservationIgnored private var directory: URL?

    func submit(_ request: PreviewRequest?) {
        if directory != request?.directory {
            image = nil
            resolution = PlaybackResolution()
        }
        directory = request?.directory
        pending = request
        loading = request != nil && image == nil
        guard request != nil, !running else { return }
        running = true
        Task {
            defer { running = false }
            while let job = pending {
                pending = nil
                var frame = job
                frame.canvas = resolution.size(for: job.canvas, playing: job.playing)
                let start = CACurrentMediaTime()
                let result = await renderer.render(frame)
                guard directory == job.directory else { continue }
                // A live divider drag can change the canvas on every tick. Present
                // the in-flight frame during playback while the newest size renders.
                if let next = pending, next.document != job.document || (!job.playing && next.canvas != job.canvas) ||
                    next.playing != job.playing ||
                    abs(next.time - job.time) > 0.5 {
                    continue
                }
                if job.playing { resolution.record(renderTime: CACurrentMediaTime() - start) }
                image = result
                loading = false
            }
        }
    }
}
