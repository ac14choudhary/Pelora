import AppKit
import PeloraCore
import SwiftUI

struct StagePreview: View {
    @Bindable var model: AppModel
    @State private var previewState = StageFrames()

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                PeloraTheme.paper
                preview(in: proxy.size)
                    .onChange(of: PreviewRequest(model: model), initial: true) { _, request in
                        previewState.submit(request)
                    }
            }
        }
        .padding(16)
        .onDisappear { previewState.submit(nil) }
    }

    @ViewBuilder
    private func preview(in size: CGSize) -> some View {
        let canvas = fittedCanvas(in: size)
        ZStack {
            if let image = previewState.image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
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

    private func fittedCanvas(in size: CGSize) -> CGSize {
        let ratio = model.document.style.aspect.ratio
        let maxWidth = size.width
        let maxHeight = size.height
        if maxWidth / maxHeight > ratio {
            return CGSize(width: maxHeight * ratio, height: maxHeight)
        }
        return CGSize(width: maxWidth, height: maxWidth / ratio)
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

    @MainActor init?(model: AppModel) {
        guard let url = model.projectURL, !model.document.timeline.clips.isEmpty else { return nil }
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
        let size = CanvasMath.size(aspect: doc.style.aspect, longEdge: request.playing ? 1024 : 1280)
        let canvas = CGSize(width: size.width, height: size.height)
        let background = doc.style.background
        let finish = doc.resolvedFinish
        let animate = request.playing && background.kind == .motion &&
            !(finish.transparentBackdrop && doc.export.format == .prores && doc.export.proresProfile.keepsAlpha)
        if animate {
            motion.prepare(background.motion ?? MotionBackground(), time: request.time, size: canvas, blur: finish.backgroundBlur)
        } else {
            motion.endPlayback()
        }
        let screenURL = request.directory.appendingPathComponent(take.screenFile)
        await sampler.prepare(screenURL)
        if doc.showsCamera(for: take, atOutputTime: request.time), let camera = take.cameraFile {
            await sampler.prepare(request.directory.appendingPathComponent(camera))
        }
        return autoreleasepool {
            let buffer = request.playing && !finish.focusGlass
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
    @ObservationIgnored private var directory: URL?

    func submit(_ request: PreviewRequest?) {
        if directory != request?.directory { image = nil }
        directory = request?.directory
        pending = request
        loading = request != nil && image == nil
        guard request != nil, !running else { return }
        running = true
        Task {
            defer { running = false }
            while let job = pending {
                pending = nil
                let result = await renderer.render(job)
                guard directory == job.directory else { continue }
                if let next = pending, next.document != job.document || abs(next.time - job.time) > 0.5 {
                    continue
                }
                image = result
                loading = false
            }
        }
    }
}
