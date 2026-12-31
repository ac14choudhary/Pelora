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
        .padding(24)
        .onDisappear { previewState.submit(nil) }
    }

    @ViewBuilder
    private func preview(in size: CGSize) -> some View {
        let canvas = fittedCanvas(in: size)
        ZStack {
            background
            if let image = previewState.image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .frame(width: canvas.width, height: canvas.height)
                    .clipShape(RoundedRectangle(cornerRadius: PeloraTheme.radiusLarge, style: .continuous))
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

    private var background: some View {
        LinearGradient(
            colors: [
                Color(red: 0.93, green: 0.90, blue: 0.84),
                Color(red: 0.78, green: 0.86, blue: 0.84)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .opacity(0.0)
    }

    private func fittedCanvas(in size: CGSize) -> CGSize {
        let ratio = model.document.style.aspect.ratio
        let maxWidth = size.width - 16
        let maxHeight = size.height - 16
        if maxWidth / maxHeight > ratio {
            return CGSize(width: maxHeight * ratio, height: maxHeight)
        }
        return CGSize(width: maxWidth, height: maxWidth / ratio)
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
