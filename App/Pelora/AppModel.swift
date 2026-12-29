import AppKit
import Foundation
import PeloraCore
import ScreenCaptureKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    var document = ProjectDocument(name: "Untitled film")
    var projectURL: URL?
    var playhead: Double = 0
    var isPlaying = false
    var selectedClipID: UUID?
    var selectedZoomID: UUID?
    var statusMessage = "Ready to record a take."
    var isRecording = false
    var isPaused = false
    var elapsed: Double = 0
    var exportProgress: Double = 0
    var isExporting = false
    var showRecorder = false
    var showExporter = false
    var displays: [SCDisplay] = []
    var windows: [SCWindow] = []
    var lastError: String?

    let capture = CaptureCoordinator()
    let hotkeys = HotkeyCenter()
    private var recordTimer: Timer?
    private var playTimer: Timer?

    var selectedClip: Clip? {
        document.timeline.clips.first { $0.id == selectedClipID }
    }

    func bootstrap() {
        hotkeys.onToggleRecord = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if self.isRecording {
                    await self.finishRecording()
                } else {
                    self.showRecorder = true
                }
            }
        }
        hotkeys.onPause = { [weak self] in
            Task { @MainActor in self?.togglePause() }
        }
        hotkeys.start()
        Task { await refreshSources() }
    }

    func refreshSources() async {
        do {
            displays = try await capture.availableDisplays()
            windows = try await capture.availableWindows()
        } catch {
            lastError = "Pelora needs Screen Recording permission to list displays and windows."
        }
    }

    func ensureProject() throws -> URL {
        if let projectURL { return projectURL }
        let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        let folder = movies.appendingPathComponent("Pelora", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let url = folder.appendingPathComponent("Film-\(stamp).pelora", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        projectURL = url
        return url
    }

    func startRecording(_ options: RecordingOptions) async {
        lastError = nil
        guard !isRecording else { return }
        if !PermissionCenter.screenRecordingGranted() {
            PermissionCenter.requestScreenRecording()
            showRecorder = false
            statusMessage = "Allow Screen Recording, then start the take again."
            return
        }
        if !PermissionCenter.accessibilityGranted() {
            PermissionCenter.requestAccessibility()
            statusMessage = "Allow Accessibility so pointer motion can be stored separately from the picture."
        }
        var options = options
        if options.microphone {
            let granted = await PermissionCenter.requestMicrophone()
            if !granted {
                options.microphone = false
                statusMessage = "Microphone permission was not granted. The take continues without narration."
            }
        }
        if options.camera {
            let granted = await PermissionCenter.requestCamera()
            if !granted {
                options.camera = false
                statusMessage = "Camera permission was not granted. The take continues without the camera."
            }
        }
        do {
            let project = try ensureProject()
            try await capture.start(options, into: project)
            isRecording = true
            isPaused = false
            showRecorder = false
            statusMessage = "Recording. The pointer is stored separately from the picture."
            recordTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.elapsed = self?.capture.elapsed ?? 0
                }
            }
        } catch {
            lastError = error.localizedDescription
            statusMessage = error.localizedDescription
        }
    }

    func togglePause() {
        guard isRecording else { return }
        if capture.isPaused {
            capture.resume()
            isPaused = false
            statusMessage = "Recording."
        } else {
            capture.pause()
            isPaused = true
            statusMessage = "Paused."
        }
    }

    func finishRecording() async {
        guard isRecording else { return }
        recordTimer?.invalidate()
        recordTimer = nil
        do {
            let index = document.takes.count + 1
            let finished = try await capture.stop(name: "Take \(index)")
            document.appendTake(finished.take)
            selectedClipID = document.timeline.clips.last?.id
            playhead = max(0, document.timeline.outputDuration - finished.take.duration)
            isRecording = false
            isPaused = false
            statusMessage = "Take \(index) is on the film. Zooms were planned from clicks and typing."
            try save()
        } catch {
            lastError = error.localizedDescription
            isRecording = false
        }
    }

    func save() throws {
        let url = try ensureProject()
        try ProjectPackage.write(document, to: url)
    }

    func openProject() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose a Pelora film package."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            document = try ProjectPackage.read(from: url)
            projectURL = url
            selectedClipID = document.timeline.clips.first?.id
            playhead = 0
            statusMessage = "Opened \(document.name)."
        } catch {
            lastError = error.localizedDescription
        }
    }

    func splitAtPlayhead() {
        if let id = document.timeline.split(atOutputTime: playhead) {
            selectedClipID = id
        }
    }

    func deleteSelectedClip() {
        guard let selectedClipID else { return }
        document.timeline.delete(clipID: selectedClipID)
        self.selectedClipID = document.timeline.clips.first?.id
        playhead = min(playhead, document.timeline.outputDuration)
    }

    func trimSelected(sourceStart: Double? = nil, sourceEnd: Double? = nil) {
        guard let clip = selectedClip, let take = document.take(id: clip.takeID) else { return }
        document.timeline.trim(
            clipID: clip.id,
            sourceStart: sourceStart,
            sourceEnd: sourceEnd,
            takeDuration: take.duration
        )
        playhead = min(playhead, document.timeline.outputDuration)
    }

    func moveSelectedClip(by offset: Int) {
        guard let selectedClipID,
              let index = document.timeline.clips.firstIndex(where: { $0.id == selectedClipID }) else { return }
        document.timeline.move(clipID: selectedClipID, to: index + offset)
    }

    func togglePlayback() {
        if isPlaying {
            stopPlayback()
            return
        }
        guard document.timeline.outputDuration > 0 else { return }
        if playhead >= document.timeline.outputDuration - 0.02 {
            playhead = 0
        }
        isPlaying = true
        playTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isPlaying else { return }
                self.playhead += 1.0 / 30.0
                if self.playhead >= self.document.timeline.outputDuration {
                    self.playhead = self.document.timeline.outputDuration
                    self.stopPlayback()
                }
            }
        }
    }

    func stopPlayback() {
        isPlaying = false
        playTimer?.invalidate()
        playTimer = nil
    }

    func chooseBackgroundImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff, .webP]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose a backdrop image."
        guard panel.runModal() == .OK, let source = panel.url else { return }
        do {
            let project = try ensureProject()
            let folder = project.appendingPathComponent("backgrounds", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let destination = folder.appendingPathComponent(source.lastPathComponent)
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.copyItem(at: source, to: destination)
            document.style.background.kind = .image
            document.style.background.imageFile = "backgrounds/\(source.lastPathComponent)"
            statusMessage = "Backdrop image added."
        } catch {
            lastError = error.localizedDescription
        }
    }

    func setSelectedSpeed(_ speed: Double) {
        guard let selectedClipID else { return }
        document.timeline.setSpeed(clipID: selectedClipID, speed: speed)
        playhead = min(playhead, document.timeline.outputDuration)
    }

    func addManualZoom() {
        guard let moment = document.timeline.locate(outputTime: playhead) else { return }
        let zoom = ZoomSegment(
            takeID: moment.clip.takeID,
            sourceStart: moment.sourceTime,
            sourceEnd: min(moment.clip.sourceEnd, moment.sourceTime + 2),
            scale: document.zoomSettings.scale,
            focus: .pinned,
            pinnedPoint: momentSourceCursor(moment),
            generated: false
        )
        document.zooms.append(zoom)
        selectedZoomID = zoom.id
    }

    func deleteCaptionAndCut(_ cue: CaptionCue) {
        var cues = document.captions
        CaptionEditor.applyDeletions(cueIDs: [cue.id], cues: &cues, timeline: &document.timeline)
        document.captions = cues
    }

    func generateCaptions() async {
        let take = selectedClip.flatMap { document.take(id: $0.takeID) } ?? document.takes.last
        guard let take else { return }
        let project = projectURL
        let audioName = take.microphoneFile ?? take.screenFile
        guard let project else { return }
        do {
            let cues = try await SpeechCaptioner.transcribe(
                audioURL: project.appendingPathComponent(audioName),
                takeID: take.id
            )
            document.captions.removeAll { $0.takeID == take.id }
            document.captions.append(contentsOf: cues)
            statusMessage = "Captions were written on this Mac."
        } catch {
            lastError = error.localizedDescription
        }
    }

    func scanCurrentFrameForSecrets() {
        guard let projectURL,
              let moment = document.timeline.locate(outputTime: playhead),
              let take = document.take(id: moment.clip.takeID) else { return }
        let sampler = MediaSampler()
        let url = projectURL.appendingPathComponent(take.screenFile)
        guard let image = sampler.image(at: moment.sourceTime, url: url) else { return }
        let masks = VisionRedactor.masks(in: image, takeID: take.id, sourceTime: moment.sourceTime)
        document.masks.append(contentsOf: masks)
        statusMessage = masks.isEmpty ? "No sensitive text stood out on this frame." : "Covered \(masks.count) sensitive regions. Review them before export."
    }

    func exportFilm() async {
        guard let projectURL else { return }
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "\(document.name).\(document.export.format.fileExtension)"
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        isExporting = true
        exportProgress = 0
        do {
            try save()
            try await ExportService.export(
                document: document,
                projectDirectory: projectURL,
                to: destination
            ) { [weak self] value in
                Task { @MainActor in self?.exportProgress = value }
            }
            statusMessage = document.export.copyToClipboard ? "Exported and copied." : "Exported \(destination.lastPathComponent)."
            NSWorkspace.shared.activateFileViewerSelecting([destination])
        } catch {
            lastError = error.localizedDescription
        }
        isExporting = false
        showExporter = false
    }

    private func momentSourceCursor(_ moment: LocatedMoment) -> Vec2 {
        document.take(id: moment.clip.takeID)?.cursor.sample(at: moment.sourceTime).position ?? Vec2(x: 0.5, y: 0.5)
    }
}
