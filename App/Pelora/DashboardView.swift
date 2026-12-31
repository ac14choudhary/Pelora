import PeloraCore
import SwiftUI

struct DashboardView: View {
    @Bindable var model: AppModel
    @State private var targeted = false
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                Text("Pelora")
                    .font(.system(size: 30, weight: .semibold, design: .serif))
                Spacer()
                Button("Open film", systemImage: "folder") { model.openProject() }
                    .toolbarTip("Open film", "Choose a saved Pelora film to edit.", shortcut: "⌘O")
                Button { model.presentRecorder() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "record.circle").foregroundStyle(PeloraTheme.clayInk)
                        Text("Record screen")
                    }
                }
                .toolbarTip("Record screen", "Choose what to record and set up your camera and audio.", shortcut: "⌘N")
            }
            .buttonStyle(PeloraButtonStyle())
            .frame(height: 40)

            importTarget

            if let error = model.lastError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                    Text(error).font(PeloraTheme.body).lineLimit(2).help(error)
                    Spacer(minLength: 0)
                    Button("Dismiss", systemImage: "xmark") { model.lastError = nil }
                        .labelStyle(.iconOnly)
                        .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .icon))
                        .toolbarTip("Dismiss", "Close this error message.")
                }
                .foregroundStyle(PeloraTheme.clayInk)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Recent films").font(.system(size: 17, weight: .semibold))
                    Spacer()
                    if let message = model.recoveredTakeMessage {
                        Button("Recover interrupted take", systemImage: "arrow.counterclockwise") {
                            model.adoptRecoveredTake()
                        }
                        .buttonStyle(PeloraButtonStyle(kind: .quiet, size: .sm))
                        .toolbarTip("Recover take", message)
                    }
                }
                .frame(height: 32)
                if model.recentProjects.isEmpty {
                    Text("Films you import, record or open will appear here.")
                        .font(PeloraTheme.body).foregroundStyle(PeloraTheme.mute)
                        .padding(.top, 4)
                    Spacer(minLength: 0)
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(model.recentProjects, id: \.self) { url in
                                RecentFilmRow(model: model, url: url)
                            }
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
        }
        .foregroundStyle(PeloraTheme.ink)
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
        .frame(maxWidth: 880, maxHeight: .infinity, alignment: .top)
        .frame(maxWidth: .infinity)
        .background(PeloraTheme.paper)
        .dropDestination(for: URL.self) { files, _ in
            guard !model.busy, !files.isEmpty, files.allSatisfy(\.isFileURL) else { return false }
            if files.count == 1, let file = files.first, file.pathExtension.lowercased() == "pelora" {
                model.openRecent(file)
            } else {
                Task { await model.importVideos(files) }
            }
            return true
        } isTargeted: { targeted = $0 }
    }

    private var importTarget: some View {
        let border = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button { model.importVideo() } label: {
            VStack(spacing: 12) {
                FilmArtwork()
                Text(targeted ? "Drop to import" : "Import video")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)
                    .frame(height: 36)
                    .background(PeloraTheme.lagoon, in: RoundedRectangle(cornerRadius: 8))
                Text("Drop one or more videos here or click to browse")
                    .font(PeloraTheme.body)
                    .foregroundStyle(PeloraTheme.mute)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 200)
            .background(PeloraTheme.card, in: border)
            .overlay(border.fill(PeloraTheme.lagoon.opacity(targeted ? 0.10 : hovering ? 0.035 : 0)))
            .overlay(border.strokeBorder(PeloraTheme.lagoon.opacity(targeted || hovering ? 1 : 0.40),
                                         style: StrokeStyle(lineWidth: targeted ? 2 : 1, dash: [6, 5])))
            .contentShape(border)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel("Import video")
        .accessibilityHint("Choose one or more videos to start a new film.")
        .help("Import video into a new film (⇧⌘I)")
    }
}

private struct RecentFilmRow: View {
    let model: AppModel
    let url: URL
    @State private var hovering = false
    @State private var modified: Date?

    var body: some View {
        Button { model.openRecent(url) } label: {
            HStack(spacing: 12) {
                Image(systemName: "film")
                    .font(.system(size: 17))
                    .foregroundStyle(PeloraTheme.lagoon)
                Text(model.filmTitle(for: url))
                    .font(.system(size: 14, weight: .medium))
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                if let modified {
                    Text(modified, format: .dateTime.month().day().year().hour().minute())
                        .font(PeloraTheme.label).foregroundStyle(PeloraTheme.mute)
                        .fixedSize()
                }
                Image(systemName: "chevron.right").font(PeloraTheme.section)
                    .foregroundStyle(PeloraTheme.mute)
            }
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(hovering ? PeloraTheme.hover : .clear, in: RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .bottom) { PeloraTheme.line.frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Open \(url.lastPathComponent)")
        .task(id: url) {
            modified = await Task.detached(priority: .utility) { [url] in
                try? url.appendingPathComponent(ProjectPackage.manifestName)
                    .resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            }.value
        }
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
    }
}

private struct FilmArtwork: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(red: 0.89, green: 0.74, blue: 0.55))
                .rotationEffect(.degrees(-12)).offset(x: -9, y: -3)
            ZStack {
                LinearGradient(colors: [Color(red: 0.33, green: 0.60, blue: 0.57), PeloraTheme.lagoon],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(Color(red: 1, green: 0.80, blue: 0.50))
                    .frame(width: 10).offset(x: 23, y: -11)
                Ellipse().fill(PeloraTheme.lagoon).frame(width: 100, height: 44).offset(x: -24, y: 22)
                Ellipse().fill(Color(red: 0.09, green: 0.27, blue: 0.28))
                    .frame(width: 94, height: 44).offset(x: 26, y: 28)
                Image(systemName: "play.fill").font(.system(size: 19)).foregroundStyle(.white)
            }
            .frame(width: 76, height: 50)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .rotationEffect(.degrees(5)).offset(x: 6, y: 3)
        }
        .frame(width: 76, height: 50)
        .padding(.vertical, 8)
        .accessibilityHidden(true)
    }
}
