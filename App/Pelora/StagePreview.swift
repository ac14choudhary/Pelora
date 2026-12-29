import AppKit
import PeloraCore
import SwiftUI

struct StagePreview: View {
    @Bindable var model: AppModel
    @State private var sampler = MediaSampler()

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                PeloraTheme.paper
                preview(in: proxy.size)
            }
        }
        .padding(24)
    }

    @ViewBuilder
    private func preview(in size: CGSize) -> some View {
        let canvas = fittedCanvas(in: size)
        ZStack {
            background
            if let image = currentFrame() {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .frame(width: canvas.width, height: canvas.height)
                    .clipShape(RoundedRectangle(cornerRadius: PeloraTheme.radiusLarge, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 18, y: 8)
            } else {
                KitCard {
                    VStack(spacing: 8) {
                        Text("The stage is empty")
                            .font(PeloraTheme.title)
                            .foregroundStyle(PeloraTheme.ink)
                        Text("Start a take. Pelora frames it after you stop.")
                            .font(PeloraTheme.body)
                            .foregroundStyle(PeloraTheme.mute)
                        Button("New Take") { model.showRecorder = true }
                            .buttonStyle(PeloraButtonStyle(kind: .primary))
                            .accessibilityLabel("New Take")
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

    private func currentFrame() -> CGImage? {
        guard let projectURL = model.projectURL,
              let moment = model.document.timeline.locate(outputTime: model.playhead),
              let take = model.document.take(id: moment.clip.takeID) else { return nil }
        let screenURL = projectURL.appendingPathComponent(take.screenFile)
        guard let screen = sampler.image(at: moment.sourceTime, url: screenURL) else { return nil }
        let delay = model.document.resolvedFinish.cameraDelay
        let camera = take.cameraFile.flatMap { sampler.image(at: max(0, moment.sourceTime - delay), url: projectURL.appendingPathComponent($0)) }
        let canvasSize = model.document.export.canvas(aspect: model.document.style.aspect)
        let scale = min(1280.0 / Double(max(canvasSize.width, 1)), 1280.0 / Double(max(canvasSize.height, 1)), 1)
        let preview = CGSize(
            width: max((Double(canvasSize.width) * scale).rounded(), 2),
            height: max((Double(canvasSize.height) * scale).rounded(), 2)
        )
        let background = backgroundImage(projectURL: projectURL)
        return FrameComposer.render(
            screen: screen,
            camera: camera,
            document: model.document,
            outputTime: model.playhead,
            canvas: preview,
            backgroundImage: background
        )
    }

    private func backgroundImage(projectURL: URL) -> CGImage? {
        guard model.document.style.background.kind == .image,
              let file = model.document.style.background.imageFile else { return nil }
        guard let image = NSImage(contentsOf: projectURL.appendingPathComponent(file)) else { return nil }
        var rect = CGRect(origin: .zero, size: image.size)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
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
