import AppKit
import QuartzCore
import AVFoundation
import Foundation
import PeloraCore
import ScreenCaptureKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()
    private let persistsPreferences: Bool
    private let projectsFolder: URL
    @ObservationIgnored private var didBootstrap = false
    @ObservationIgnored var reopenWindow: (() -> Void)?

    private let makeAudioPlayer: (AVPlayerItem) -> AVPlayer

    init(persistsPreferences: Bool = true, projectsFolder: URL? = nil,
         makeAudioPlayer: @escaping (AVPlayerItem) -> AVPlayer = { AVPlayer(playerItem: $0) }) {
        let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        self.projectsFolder = projectsFolder ?? movies.appendingPathComponent("Pelora", isDirectory: true)
        self.makeAudioPlayer = makeAudioPlayer
        self.persistsPreferences = persistsPreferences
        self.panels = EditorPanels(defaults: persistsPreferences ? .standard : nil)
        capture.onStreamStopped = { [weak self] in
            guard let self, self.isRecording, !self.isStopping else { return }
            Task { await self.finishRecording() }
        }
    }

    var document = ProjectDocument(name: "Untitled film")
    var projectURL: URL?
    @ObservationIgnored private var savedDocument: ProjectDocument?
    var playhead: Double = 0
    var isPlaying = false
    var selectedClipID: UUID?
    var selectedZoomID: UUID?
    var statusMessage = "Ready to record a take."
    var isRecording = false
    var showRecordingControls = true
    var showCameraPreview = true
    private(set) var cameraPreviewVisible = false
    var canShowCameraPreview: Bool {
        isRecording && !isStopping && lastRecordingOptions?.camera == true && capture.canShowOverlays
    }

    func setCameraPreviewVisible(_ visible: Bool) {
        if visible && canShowCameraPreview {
            cameraPreviewVisible = LiveCameraPanel.shared.show(model: self)
        } else {
            LiveCameraPanel.shared.hide()
            cameraPreviewVisible = false
        }
    }

    private func endCameraPreview() {
        LiveCameraPanel.shared.finish()
        cameraPreviewVisible = false
    }

    private(set) var recordingBarVisible = false
    var canShowRecordingBar: Bool { isRecording && capture.canShowOverlays }

    func setRecordingBarVisible(_ visible: Bool) {
        recordingBarVisible = visible && canShowRecordingBar
        if recordingBarVisible {
            RecordingHUD.shared.show(model: self)
        } else {
            RecordingHUD.shared.hide()
        }
    }

    var isPaused = false
    var elapsed: Double = 0
    var exportProgress: Double = 0
    private var exportStarted = Date()

    var exportStatus: String {
        let percent = min(100, max(0, Int(exportProgress * 100)))
        guard exportProgress >= 0.03 else { return "Rendering \(percent)%" }
        let remaining = -exportStarted.timeIntervalSinceNow * (1 - exportProgress) / exportProgress
        guard remaining > 1 else { return "Finishing export…" }
        let seconds = Int(remaining.rounded(.up))
        return "Rendering \(percent)% · About \(seconds / 60)m \(seconds % 60)s left"
    }
    var isExporting = false
    var showRecorder = false
    var showExporter = false
    var screenAccess = ScreenAccess.unchecked
    var audioApps: [SCRunningApplication] = []
    @ObservationIgnored private var sourceRevision = 0
    var displays: [SCDisplay] = []
    var windows: [SCWindow] = []
    var lastError: String?
    var presets: [LookPreset] = []
    var speakerNotes = ""
    var showNotes = false
    var notesFontSize = 16.0
    var notesOpacity = 1.0
    var notesScroll = 0.0
    var showCommandMenu = false {
        didSet { if !showCommandMenu { commandQuery = "" } }
    }
    @ObservationIgnored var focusedSlider: UUID?
    var commandQuery = ""
    var waveforms: [UUID: TakeWaveform] = [:]
    var viewport = TimelineViewport()
    var repeatPreview = false
    var copiedClip: Clip?
    var copiedZoom: ZoomSegment?
    var canExport: Bool {
        workspace == .editor && !busy && !isScanningText && !isScanningFaces && !isTranscribing && !document.timeline.clips.isEmpty
    }

    private func resetFilmTools() {
        focusedSlider = nil
        lastTextEdit = nil
        resetPrivacySession()
        savedDocument = nil
        viewport = TimelineViewport()
        repeatPreview = false
        copiedClip = nil
        copiedZoom = nil
        waveforms.removeAll()
    }

    let panels: EditorPanels
    var showsClips = true
    var showsTimelineTracks = true
    var showsInspector = true
    var inspector = InspectorTab.frame {
        // Clicking an item in the timeline also reopens its inspector
        // when the hidden tab was already selected.
        didSet { showsInspector = true }
    }
    var isStarting = false
    var isStopping = false
    weak var mainWindow: NSWindow?
    enum Workspace { case dashboard, recorder, editor }

    var workspace: Workspace {
        if showRecorder || isRecording || isStarting { return .recorder }
        return document.takes.isEmpty ? .dashboard : .editor
    }
    var usesLauncher: Bool { workspace != .editor }
    private var isRecovering = false
    var isImporting = false
    var busy: Bool { isStarting || isRecording || isStopping || isExporting || isImporting || isRecovering }
    var importAction: String { document.takes.isEmpty ? "Import Video…" : "Add Video to Film…" }
    var dashboardAction: String { document.takes.isEmpty ? "Show Dashboard" : "Save & Show Dashboard" }

    func presentDashboard() {
        guard !busy else { return }
        returnToWindow()
        stopPlayback()
        if !document.takes.isEmpty {
            do {
                try save()
            } catch {
                lastError = "Couldn’t save this film. " + error.localizedDescription
                return
            }
        }
        if !document.takes.isEmpty || projectURL != nil {
            resetFilmTools()
            projectURL = nil
            document = ProjectDocument(name: "Untitled film")
            if persistsPreferences { applyLastLookIfEmpty() }
            undoStack.removeAll()
            redoStack.removeAll()
            selectedClipID = nil
            selectedZoomID = nil
            selectedLayoutID = nil
            playhead = 0
            refreshWaveform()
        }
        lastError = nil
        showRecorder = false
    }

    func presentRecorder() {
        guard !busy else { return }
        stopPlayback()
        lastError = nil
        showRecorder = true
        returnToWindow()
    }

    private func returnToWindow() {
        if let mainWindow {
            mainWindow.makeKeyAndOrderFront(nil)
        } else {
            reopenWindow?()
        }
        if persistsPreferences { NSApp?.activate(ignoringOtherApps: true) }
    }

    var selectedLayoutID: UUID?
    var lastRecordingOptions: RecordingOptions?
    var recoveredTakeMessage: String?
    private var interruptedProjectURL: URL?
    var micLevel: Float = 0
    var isRecordingMicrophone: Bool { isRecording && lastRecordingOptions?.microphone == true }
    var solidHex = "#F5F0E6"
    var captionHex = "#F5F0E6"
    var clickHex = "#C46A3A"
    var cursorFillHex = "#FEFDFB"
    var cursorOutlineHex = "#1A1714"
    var recentProjects: [URL] = []
    private var recentTitles: [String: String] = [:]

    func filmTitle(for url: URL) -> String {
        recentTitles[url.path] ?? url.deletingPathExtension().lastPathComponent
    }
    var showShortcutList = false

    let capture = CaptureCoordinator()
    private struct EditState {
        let document: ProjectDocument
        let playhead: Double
        let clip: UUID?
        let zoom: UUID?
        let layout: UUID?
        let inspector: InspectorTab
    }

    private var editState: EditState {
        EditState(document: document, playhead: playhead, clip: selectedClipID,
                  zoom: selectedZoomID, layout: selectedLayoutID, inspector: inspector)
    }

    private func restore(_ state: EditState) {
        stopPlayback()
        lastTextEdit = nil
        document = state.document
        playhead = min(state.playhead, document.timeline.outputDuration)
        selectedClipID = state.clip ?? document.timeline.locate(outputTime: playhead)?.clip.id
        selectedZoomID = state.zoom
        selectedLayoutID = state.layout
        inspector = state.inspector
        if projectURL != nil { refreshWaveform() }
    }

    private var undoStack: [EditState] = []
    private var redoStack: [EditState] = []
    var canUndo: Bool { !busy && !undoStack.isEmpty }
    var canRedo: Bool { !busy && !redoStack.isEmpty }
    let hotkeys = HotkeyCenter()
    private var recordTimer: Timer?
    @ObservationIgnored private var audioPreparation: Task<Void, Never>?
    @ObservationIgnored private var audioPlayer: AVPlayer?
    @ObservationIgnored private var displayLink: CADisplayLink?
    private var playTimer: Timer?
    @ObservationIgnored private var lastPlaybackTick: TimeInterval = 0

    var selectedClip: Clip? {
        document.timeline.clips.first { $0.id == selectedClipID }
    }

    var selectedCameraVisible: Bool {
        get {
            guard let clip = selectedClip, let take = document.take(id: clip.takeID) else { return false }
            return document.showsCamera(for: take, atOutputTime: playhead)
        }
        set {
            guard let clip = selectedClip,
                  let index = document.takes.firstIndex(where: { $0.id == clip.takeID }),
                  document.takes[index].cameraFile != nil else { return }
            document.takes[index].cameraVisible = newValue
        }
    }

    func bootstrap() {
        guard !didBootstrap else { return }
        didBootstrap = true
        hotkeys.onToggleRecord = { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                if self.isRecording {
                    await self.finishRecording()
                } else {
                    self.presentRecorder()
                }
            }
        }
        hotkeys.onPause = { [weak self] in
            Task { @MainActor in self?.togglePause() }
        }
        hotkeys.onFlag = { [weak self] in
            Task { @MainActor in self?.flagMoment() }
        }
        hotkeys.start()
        loadPresets()
        applyLastLookIfEmpty()
        loadRecents()
        recoverInterruptedTakes()
    }

    var finish: FilmFinish {
        get { document.resolvedFinish }
        set { document.finish = newValue }
    }

    private enum TextTarget: Equatable {
        case film, caption(UUID)
    }
    @ObservationIgnored private var lastTextEdit: (target: TextTarget, time: TimeInterval)?

    private func beginTextChange(_ target: TextTarget) {
        let now = ProcessInfo.processInfo.systemUptime
        if lastTextEdit?.target != target || now - (lastTextEdit?.time ?? 0) > 1 { checkpoint() }
        lastTextEdit = (target, now)
    }

    func renameFilm(_ name: String) {
        guard name != document.name else { return }
        beginTextChange(.film)
        document.name = name
    }

    func checkpoint() {
        lastTextEdit = nil
        undoStack.append(editState)
        if undoStack.count > 40 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    func undo() {
        guard !busy else { return }
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(editState)
        restore(previous)
        lastError = nil
        statusMessage = "Edit undone."
    }

    func redo() {
        guard !busy else { return }
        guard let next = redoStack.popLast() else { return }
        undoStack.append(editState)
        restore(next)
        lastError = nil
        statusMessage = "Edit redone."
    }

    private var recordingFlags: [Double] = []

    func flagMoment() {
        guard isRecording, !isStopping else { return }
        recordingFlags.append(capture.elapsed)
        statusMessage = "Flagged \(String(format: "%.1f", capture.elapsed))s."
    }

    func refreshSources(force: Bool) async {
        guard !busy else { return }
        sourceRevision += 1
        let revision = sourceRevision
        guard screenAccess.shouldQuery(force: force, preflight: PermissionCenter.screenAccessHint()) else {
            screenAccess = .unchecked
            return
        }
        screenAccess = .checking
        do {
            let sources = try await capture.sources()
            guard revision == sourceRevision else { return }
            displays = sources.displays
            windows = sources.windows
            audioApps = sources.apps
            screenAccess = .discovered(displays: displays.count)
            if screenAccess == .ready {
                PermissionCenter.log.notice("ScreenCaptureKit access verified. A display is available.")
            }
        } catch {
            guard revision == sourceRevision else { return }
            displays = []
            windows = []
            audioApps = []
            screenAccess = .failure(error)
            PermissionCenter.log.notice("ScreenCaptureKit source query failed with code \((error as NSError).code, privacy: .public).")
        }
    }

    private func createProject() throws -> URL {
        let files = FileManager.default
        try files.createDirectory(at: projectsFolder, withIntermediateDirectories: true)
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        // Even two imports in the same second must have separate packages.
        var name = "Film-\(stamp).pelora"
        if files.fileExists(atPath: projectsFolder.appendingPathComponent(name).path) {
            name = "Film-\(stamp)-\(UUID().uuidString.prefix(6)).pelora"
        }
        let url = projectsFolder.appendingPathComponent(name, isDirectory: true)
        try files.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }

    func ensureProject() throws -> URL {
        if let projectURL { return projectURL }
        let url = try createProject()
        projectURL = url
        return url
    }

    func startRecording(_ options: RecordingOptions) async {
        lastError = nil
        guard !busy else { return }
        stopPlayback()
        isStarting = true
        defer { isStarting = false }
        // The stream itself validates the grant. A Core Graphics preflight
        // cannot validate a one-time macOS picker selection or a USB device.
        if !PermissionCenter.accessibilityGranted() {
            statusMessage = "Recording without cursor effects."
        }
        if options.microphone {
            guard await PermissionCenter.requestMicrophone() else {
                lastError = "Allow Microphone in System Settings or turn it off to record without narration."
                return
            }
        }
        if options.camera {
            guard await PermissionCenter.requestCamera() else {
                lastError = "Allow Camera in System Settings or turn off Camera to record the screen alone."
                return
            }
        }
        if lowDiskSpace() {
            lastError = "This Mac is low on disk space. Free some room before recording."
            return
        }
        do {
            let project = try ensureProject()
            SpeakerNotesPanel.shared.hide()
            mainWindow?.orderOut(nil)
            lastRecordingOptions = options
            recordingFlags.removeAll()
            try await capture.start(options, into: project)
            PermissionCenter.log.notice("Capture started.")
            elapsed = 0
            micLevel = 0
            isRecording = true
            setRecordingBarVisible(showRecordingControls)
            setCameraPreviewVisible(options.camera && showCameraPreview)
            if showNotes && capture.canShowOverlays { SpeakerNotesPanel.shared.show(model: self) }
            isPaused = false
            showRecorder = false
            statusMessage = capture.recordsSystemPointer ? "Recording with the Mac pointer in the video." : "Recording."
            recordTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.elapsed = self?.capture.elapsed ?? 0
                    self?.micLevel = self?.capture.microphoneLevel ?? 0
                }
            }
        } catch {
            endCameraPreview()
            recoverInterruptedTakes()
            returnToWindow()
            setRecordingBarVisible(false)
            if ScreenAccess.failure(error) == .denied {
                screenAccess = .denied
                lastError = nil
                statusMessage = "macOS declined this capture. Check access or use the macOS picker."
            } else {
                lastError = error.localizedDescription
                statusMessage = error.localizedDescription
            }
        }
    }

    func togglePause() {
        guard isRecording, !isStopping else { return }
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
        guard isRecording, !isStopping else { return }
        isStopping = true
        defer {
            isStopping = false
            isPaused = false
            SpeakerNotesPanel.shared.hide()
            returnToWindow()
        }
        recordTimer?.invalidate()
        recordTimer = nil
        endCameraPreview()
        do {
            let index = document.takes.count + 1
            let finished = try await capture.stop(name: "Take \(index)")
            let offset = document.timeline.outputDuration
            if !document.takes.isEmpty { checkpoint() }
            document.appendRecording(finished.take)
            if !recordingFlags.isEmpty {
                finish.flags.append(contentsOf: recordingFlags.map { offset + min($0, finished.take.duration) })
                recordingFlags.removeAll()
            }
            inspector = .frame
            selectedClipID = document.timeline.clips.last?.id
            selectedZoomID = nil
            selectedLayoutID = nil
            playhead = document.timeline.outputStart(ofClipAt: document.timeline.clips.count - 1)
            isRecording = false
            isPaused = false
            setRecordingBarVisible(false)
            SpeakerNotesPanel.shared.hide()
            statusMessage = capture.recordsSystemPointer
                ? "Recorded the Mac pointer in the video. Allow Accessibility for editable cursor effects."
                : "Take \(index) added to the timeline."
            var warnings: [String] = []
            if lastRecordingOptions?.camera == true, finished.take.cameraFile == nil {
                warnings.append("No camera video was saved. Check the camera connection.")
            }
            if lastRecordingOptions?.microphone == true, finished.take.microphoneFile == nil {
                warnings.append("No microphone audio was saved. Check the input in Recording options.")
            }
            if !warnings.isEmpty {
                lastError = "The screen was recorded. " + warnings.joined(separator: " ")
            }
            try save()
            try finished.markSaved()
            refreshWaveform()
        } catch {
            lastError = error.localizedDescription
            isRecording = false
            setRecordingBarVisible(false)
            recoverInterruptedTakes()
        }
    }

    @discardableResult
    func discardRecording() async -> Bool {
        guard isRecording, !isStopping else { return false }
        isStopping = true
        defer {
            isRecording = false
            isStopping = false
            isPaused = false
            setRecordingBarVisible(false)
            SpeakerNotesPanel.shared.hide()
            returnToWindow()
        }
        recordTimer?.invalidate()
        recordTimer = nil
        endCameraPreview()
        recordingFlags.removeAll()
        do {
            try await capture.discard()
            statusMessage = "Take discarded."
            return true
        } catch {
            lastError = "Couldn’t discard the recording. " + error.localizedDescription
            recoverInterruptedTakes()
            return false
        }
    }

    func restartRecording() async {
        guard !isStopping, isRecording, let options = lastRecordingOptions else { return }
        guard await discardRecording() else { return }
        if case .shared = options.target {
            // A new take needs a new selection from the system picker.
            presentRecorder()
            return
        }
        await startRecording(options)
    }

    func saveFromMenu() {
        do {
            try save()
            statusMessage = "Film saved."
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    func save() throws {
        let url = try ensureProject()
        var finish = document.resolvedFinish
        finish.playhead = playhead
        document.finish = finish
        try writeManifest(document, at: url)
        savedDocument = document
        if persistsPreferences { persistLastLook() }
        rememberRecent(url)
    }

    private func writeManifest(_ film: ProjectDocument, at url: URL) throws {
        let manifest = url.appendingPathComponent(ProjectPackage.manifestName)
        let backup = url.appendingPathComponent("manifest.bak")
        guard FileManager.default.fileExists(atPath: url.path) else { throw CocoaError(.fileNoSuchFile) }
        // Never remove an existing backup to make room for a failed write.
        if let previous = try? Data(contentsOf: manifest) {
            try? previous.write(to: backup, options: .atomic)
        }
        try ProjectPackage.write(film, to: url)
    }

    func openProject() {
        guard !busy else { return }
        returnToWindow()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.treatsFilePackagesAsDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose a Pelora film package."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        openRecent(url)
    }

    var selectedClipIndex: Int? {
        document.timeline.clips.firstIndex { $0.id == selectedClipID }
    }

    var canSplit: Bool {
        guard !busy, let moment = document.timeline.locate(outputTime: playhead) else { return false }
        return moment.sourceTime > moment.clip.sourceStart + 0.04 && moment.sourceTime < moment.clip.sourceEnd - 0.04
    }

    var canAddZoom: Bool {
        guard !busy, let moment = document.timeline.locate(outputTime: playhead) else { return false }
        return moment.clip.sourceEnd - moment.sourceTime > 0.1
    }

    func canMoveClip(by offset: Int) -> Bool {
        guard !busy, let index = selectedClipIndex else { return false }
        return offset != 0 && document.timeline.clips.indices.contains(index + offset)
    }

    func seek(to time: Double) {
        stopPlayback()
        playhead = max(0, min(time, document.timeline.outputDuration))
        followPlayhead()
    }

    private func followPlayhead() {
        let clip = document.timeline.locate(outputTime: playhead)?.clip
        guard selectedClipID != clip?.id else { return }
        selectedClipID = clip?.id
        if let zoom = document.zooms.first(where: { $0.id == selectedZoomID }),
           zoom.takeID != clip?.takeID || zoom.sourceEnd <= (clip?.sourceStart ?? 0) || zoom.sourceStart >= (clip?.sourceEnd ?? 0) {
            selectedZoomID = nil
        }
    }

    func selectClip(_ id: UUID) {
        guard let index = document.timeline.clips.firstIndex(where: { $0.id == id }) else { return }
        seek(to: document.timeline.outputStart(ofClipAt: index))
        selectedZoomID = nil
        selectedLayoutID = nil
        inspector = .clip
    }

    func selectZoom(_ id: UUID, in span: OutputSpan) {
        seek(to: span.start + span.duration / 2)
        selectedZoomID = id
        inspector = .zoom
    }

    func previewZoom(_ id: UUID) {
        guard let zoom = document.zooms.first(where: { $0.id == id }) else { return }
        let spans = document.timeline.outputSpans(takeID: zoom.takeID, sourceStart: zoom.sourceStart, sourceEnd: zoom.sourceEnd)
        if let span = spans.first(where: { $0.start <= playhead && playhead < $0.end }) ?? spans.first {
            selectZoom(id, in: span)
        }
    }

    func setZoomFocus(_ focus: ZoomFocus, id: UUID) {
        guard let i = document.zooms.firstIndex(where: { $0.id == id }),
              document.zooms[i].focus != focus else { return }
        checkpoint()
        document.zooms[i].focus = focus
        document.zooms[i].generated = false
        previewZoom(id)
    }

    func setAutomaticFocus(_ focus: ZoomFocus) {
        guard document.zoomSettings.focus != focus else { return }
        checkpoint()
        document.zoomSettings.focus = focus
        for i in document.zooms.indices where document.zooms[i].generated {
            document.zooms[i].focus = focus
        }
    }

    func splitAtPlayhead() {
        guard canSplit else {
            statusMessage = "Move the playhead inside a clip to split it."
            return
        }
        stopPlayback()
        checkpoint()
        var rightID: UUID?
        let time = playhead
        document.editTimeline(playhead: time) { rightID = $0.split(atOutputTime: time) }
        if let id = rightID {
            selectClip(id)
            statusMessage = "Split into two clips. Drag the handles to trim either part."
        }
    }

    func deleteSelectedClip() {
        guard !busy, let index = selectedClipIndex, let selectedClipID else { return }
        stopPlayback()
        checkpoint()
        document.editTimeline(playhead: playhead) { $0.delete(clipID: selectedClipID) }
        let clips = document.timeline.clips
        if clips.isEmpty {
            seek(to: 0)
            selectedZoomID = nil
            selectedLayoutID = nil
            inspector = .frame
        } else {
            selectClip(clips[min(index, clips.count - 1)].id)
        }
        lastError = nil
        statusMessage = "Clip removed. Press ⌘Z to restore it."
    }

    func trimSelected(sourceStart: Double? = nil, sourceEnd: Double? = nil) {
        guard let clip = selectedClip, let take = document.take(id: clip.takeID),
              let index = selectedClipIndex else { return }
        stopPlayback()
        let original = undoStack.last?.document
        let sameClips = original?.timeline.clips.map(\.id) == document.timeline.clips.map(\.id)
        document.editTimeline(playhead: playhead, from: sameClips ? original : nil) {
            $0.trim(clipID: clip.id, sourceStart: sourceStart, sourceEnd: sourceEnd, takeDuration: take.duration)
        }
        let updated = document.timeline.clips[index]
        // Show the frame just inside the edge being trimmed, never the adjacent take.
        let start = document.timeline.outputStart(ofClipAt: index)
        playhead = sourceStart != nil ? start : start + max(0, updated.outputDuration - 1.0 / 60)
    }

    func moveSelectedClip(by offset: Int) {
        guard canMoveClip(by: offset), let selectedClipID, let index = selectedClipIndex else { return }
        stopPlayback()
        let moment = document.timeline.locate(outputTime: playhead)
        let local = moment?.clip.id == selectedClipID ? moment?.localOutputTime ?? 0 : 0
        checkpoint()
        document.editTimeline(playhead: playhead) { $0.move(clipID: selectedClipID, to: index + offset) }
        let duration = document.timeline.clips[index + offset].outputDuration
        playhead = document.timeline.outputStart(ofClipAt: index + offset) + min(local, max(duration - 0.0001, 0))
        statusMessage = "Moved clip to position \(index + offset + 1) of \(document.timeline.clips.count)."
    }

    func togglePlayback() {
        guard !busy else { return }
        if isPlaying {
            stopPlayback()
            return
        }
        guard document.timeline.outputDuration > 0 else { return }
        if playhead >= document.timeline.outputDuration {
            playhead = 0
            followPlayhead()
        }
        isPlaying = true
        guard let projectURL else {
            startPlaybackClock()
            return
        }
        let film = document
        let start = CMTime(seconds: playhead, preferredTimescale: 60_000)
        audioPreparation = Task { [weak self] in
            do {
                let sound = try await ExportService.previewSoundtrack(document: film, projectDirectory: projectURL)
                guard let self, !Task.isCancelled, self.isPlaying else { return }
                if let sound {
                    let player = self.makeAudioPlayer(sound.playerItem())
                    self.audioPlayer = player
                    let ready = await player.seek(to: start, toleranceBefore: .zero, toleranceAfter: .zero)
                    guard !Task.isCancelled, self.isPlaying, self.audioPlayer === player else { return }
                    if ready {
                        player.play()
                    } else {
                        self.audioPlayer = nil
                        self.lastError = "Couldn’t seek the audio. Pause and play again to retry."
                    }
                }
                self.startPlaybackClock()
            } catch {
                guard let self, !Task.isCancelled, self.isPlaying else { return }
                self.lastError = "Couldn’t preview the audio. \(error.localizedDescription)"
                self.startPlaybackClock()
            }
        }
    }

    private func startPlaybackClock() {
        lastPlaybackTick = CACurrentMediaTime()
        if let window = mainWindow {
            let link = window.displayLink(target: self, selector: #selector(displayTick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
            displayLink = link
            link.add(to: .main, forMode: .common)
            return
        }
        // Headless rendering tests do not own a window.
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            MainActor.assumeIsolated { self.advancePlayback(to: CACurrentMediaTime()) }
        }
        playTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func displayTick(_ link: CADisplayLink) {
        advancePlayback(to: link.targetTimestamp)
    }

    private func advancePlayback(to now: TimeInterval) {
        guard isPlaying, now > lastPlaybackTick else { return }
        let end = document.timeline.outputDuration
        var next = playhead + (now - lastPlaybackTick)
        if let player = audioPlayer {
            if player.status == .failed || player.currentItem?.status == .failed {
                lastError = "Audio playback failed. Check the source tracks in Audio."
                player.pause()
                audioPlayer = nil
            } else if player.timeControlStatus != .paused {
                // Follow the audio clock through buffering, seeks and slow renders.
                let seconds = player.currentTime().seconds
                if seconds.isFinite { next = max(playhead, seconds) }
            }
        }
        playhead = min(end, next)
        lastPlaybackTick = now
        followPlayhead()
        if playhead >= end {
            stopPlayback()
            if repeatPreview && end > 0 { togglePlayback() }
        }
    }

    func stopPlayback() {
        audioPreparation?.cancel()
        audioPreparation = nil
        audioPlayer?.pause()
        audioPlayer = nil
        displayLink?.invalidate()
        displayLink = nil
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
        guard NSImage(contentsOf: source)?.isValid == true else {
            lastError = "Pelora couldn’t read this image. Try another file."
            return
        }
        do {
            let project = try ensureProject()
            let image = try FilmMedia.add(source, to: project, folder: "backgrounds")
            checkpoint()
            document.style.background.kind = .image
            document.style.background.imageFile = image
            statusMessage = "Backdrop image added."
        } catch {
            lastError = error.localizedDescription
        }
    }

    func setSelectedSpeed(_ speed: Double) {
        guard let id = selectedClipID else { return }
        stopPlayback()
        playhead = document.changeSpeeds(of: [id], to: speed, playhead: playhead)
    }

    func addManualZoom() {
        guard canAddZoom, let moment = document.timeline.locate(outputTime: playhead) else {
            statusMessage = "Move the playhead earlier in the clip to add a zoom."
            return
        }
        stopPlayback()
        checkpoint()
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
        previewZoom(zoom.id)
        statusMessage = "Previewing the middle of the zoom. Adjust its focus in Zoom."
    }

    func deleteCaptionAndCut(_ cue: CaptionCue) {
        checkpoint()
        var cues = document.captions
        let next = document.editTimeline(playhead: playhead) {
            CaptionEditor.applyDeletions(cueIDs: [cue.id], cues: &cues, timeline: &$0)
        }
        document.captions = cues
        seek(to: next)
    }

    var captionLocaleID = ""
    private(set) var isTranscribing = false

    func generateCaptions() async {
        guard !isTranscribing, !busy else { return }
        let take = selectedClip.flatMap { document.take(id: $0.takeID) } ?? document.takes.last
        guard let take else { return }
        let project = projectURL
        let audioName = take.microphoneFile ?? take.systemAudioFile ?? take.screenFile
        guard let project else { return }
        isTranscribing = true
        lastError = nil
        defer { isTranscribing = false }
        do {
            let cues = try await SpeechCaptioner.transcribe(
                audioURL: project.appendingPathComponent(audioName),
                takeID: take.id, localeID: captionLocaleID
            )
            guard project == projectURL, document.take(id: take.id) != nil else { return }
            guard !cues.isEmpty else {
                statusMessage = "No speech found. Existing captions were kept."
                return
            }
            checkpoint()
            document.captions.removeAll { $0.takeID == take.id }
            document.captions.append(contentsOf: cues)
            statusMessage = "Captions were written on this Mac."
        } catch {
            guard project == projectURL else { return }
            lastError = error.localizedDescription
        }
    }

    // Transient editor input. Only mask geometry and categories enter the film.
    var privacyPhraseText = ""
    @ObservationIgnored private var textScan: Task<Void, Never>?
    private(set) var textScanProgress: Double?
    var isScanningText: Bool { textScanProgress != nil }

    func cancelTextScan() {
        textScan?.cancel()
        textScan = nil
        textScanProgress = nil
    }

    func resetPrivacySession() {
        cancelTextScan()
        cancelFaceScan()
        privacyPhraseText = ""
    }

    func scanCurrentFrameForSecrets() {
        guard let moment = document.timeline.locate(outputTime: playhead) else { return }
        scanText(in: moment.clip, frameTime: moment.sourceTime)
    }

    func hideSensitiveOnTake() {
        guard let clip = selectedClip else { return }
        scanText(in: clip, frameTime: nil)
    }

    private func scanText(in clip: Clip, frameTime: Double?) {
        guard !isScanningText, !busy, let projectURL,
              let take = document.take(id: clip.takeID) else { return }
        stopPlayback()
        let url = projectURL.appendingPathComponent(take.screenFile)
        let phrases = RedactionScanner.phrases(in: privacyPhraseText)
        textScanProgress = 0
        lastError = nil
        textScan = Task { [weak self] in
            guard let self else { return }
            defer {
                if !Task.isCancelled {
                    textScanProgress = nil
                    textScan = nil
                }
            }
            do {
                let (masks, usedFallback) = try await PrivacyScanner.textMasks(
                    url: url, clip: clip, frameTime: frameTime, phrases: phrases
                ) { [weak self] fraction in
                    if !Task.isCancelled { self?.textScanProgress = fraction }
                }
                guard !Task.isCancelled, self.projectURL == projectURL else { return }
                guard !busy, document.timeline.clips.contains(clip) else {
                    statusMessage = "The clip changed or is busy. Scan it again to apply covers."
                    return
                }
                let additions = RedactionScanner.newCovers(masks, existing: document.masks)
                if !masks.isEmpty, !additions.isEmpty || !finish.hideSensitive {
                    checkpoint()
                    document.masks.append(contentsOf: additions)
                    finish.hideSensitive = true
                }
                if usedFallback {
                    statusMessage = masks.isEmpty
                        ? "Fast text scan found no matches. Review the video before sharing."
                        : "Used fast text recognition. Review the covers before sharing."
                } else {
                    statusMessage = masks.isEmpty
                        ? "No matches found. Review the video before sharing."
                        : "Text scan complete. Review the covers before sharing."
                }
            } catch {
                guard !Task.isCancelled, self.projectURL == projectURL else { return }
                lastError = "The text scan couldn’t finish. Existing covers have been kept."
            }
        }
    }

    func exportFilm() async {
        guard canExport else { return }
        stopPlayback()
        guard let projectURL else { return }
        let panel = NSSavePanel()
        if let type = UTType(filenameExtension: document.export.format.fileExtension) {
            panel.allowedContentTypes = [type]
        }
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "\(document.name).\(document.export.format.fileExtension)"
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        isExporting = true
        lastError = nil
        exportStarted = Date()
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

    func speedUpTyping() {
        guard !busy, let id = selectedClipID else { return }
        var edited = document
        guard let next = edited.speedUpTyping(in: id, playhead: playhead) else {
            statusMessage = "No typing stretch to speed up in this clip."
            return
        }
        checkpoint()
        document = edited
        seek(to: next)
        statusMessage = "Typing stretches now play at 2.5×."
    }

    func importVideo() {
        guard !busy else { return }
        returnToWindow()
        stopPlayback()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        panel.allowsMultipleSelection = true
        panel.prompt = "Import"
        panel.message = document.takes.isEmpty
            ? "Choose one or more videos to start a film."
            : "Choose videos to add to the end of this film."
        guard panel.runModal() == .OK else { return }
        let urls = panel.urls
        Task { await importVideos(urls) }
    }

    func importVideos(_ sources: [URL]) async {
        guard !busy, !sources.isEmpty else { return }
        isImporting = true
        defer { isImporting = false }
        stopPlayback()
        lastError = nil
        let newFilm = document.takes.isEmpty
        do {
            let project = try projectURL ?? createProject()
            var staged: [Take] = []
            do {
                staged = try await VideoImporter.stage(sources, in: project)
                try Task.checkCancellation()
                guard let first = staged.first else { throw CocoaError(.fileReadUnknown) }
                var film = document
                let firstIndex = film.timeline.clips.count
                if newFilm { film.name = first.name }
                for take in staged { film.appendTake(take) }
                var finish = film.resolvedFinish
                finish.playhead = film.timeline.outputStart(ofClipAt: firstIndex)
                film.finish = finish
                // Only switch films once all media and the new manifest are on disk.
                try writeManifest(film, at: project)
                if !newFilm { checkpoint() }
                projectURL = project
                document = film
                savedDocument = film
                if persistsPreferences { persistLastLook() }
                rememberRecent(project)
                showRecorder = false
                selectedZoomID = nil
                selectedLayoutID = nil
                inspector = .frame
                seek(to: finish.playhead)
                refreshWaveform()
                statusMessage = staged.count == 1 ? "Imported \(first.name)." : "Imported \(staged.count) videos."
            } catch {
                VideoImporter.discard(staged, in: project)
                if projectURL == nil {
                    // rmdir only removes empty directories, never a user's files.
                    _ = rmdir(project.appendingPathComponent("takes").path)
                    _ = rmdir(project.path)
                }
                throw error
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    func chooseMusic() {
        stopPlayback()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio, .mp3, .wav, .aiff]
        panel.message = "Choose music to sit under the film."
        guard panel.runModal() == .OK, let source = panel.url else { return }
        do {
            let project = try ensureProject()
            let file = try FilmMedia.add(source, to: project, folder: "music")
            checkpoint()
            finish.musicFile = file
            lastError = nil
            statusMessage = "Music added. It loops to the length of the film."
        } catch {
            lastError = error.localizedDescription
        }
    }

    func removeMusic() {
        guard !busy, finish.musicFile != nil else { return }
        stopPlayback()
        checkpoint()
        finish.musicFile = nil
        statusMessage = "Music removed from the film."
    }

    func exportCaptions() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(document.name).srt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let text = CaptionEditor.srt(cues: document.captions, timeline: document.timeline)
            try text.write(to: url, atomically: true, encoding: .utf8)
            statusMessage = "Captions saved."
        } catch {
            lastError = error.localizedDescription
        }
    }

    func addHighlight() {
        guard let moment = document.timeline.locate(outputTime: playhead) else { return }
        checkpoint()
        document.masks.append(
            MaskRegion(
                takeID: moment.clip.takeID,
                sourceStart: max(0, moment.sourceTime - 0.2),
                sourceEnd: moment.sourceTime + 1.6,
                rect: Rect2(x: 0.28, y: 0.28, width: 0.44, height: 0.44),
                label: "highlight",
                highlight: true
            )
        )
        statusMessage = "Highlighted the middle of this frame. Adjust the film if the subject sits elsewhere."
    }

    func currentFrame() -> CGImage? {
        guard canExport, let projectURL else { return nil }
        return ExportService.renderFrame(
            document: document, projectDirectory: projectURL, time: playhead,
            canvas: FrameComposer.referenceCanvas(for: document), sampler: MediaSampler()
        )
    }

    func copyCurrentFrame() {
        guard let image = currentFrame() else {
            lastError = "Couldn’t read this frame. Check the source video."
            return
        }
        let bitmap = NSBitmapImageRep(cgImage: image)
        guard let data = bitmap.representation(using: .png, properties: [:]) else { return }
        NSPasteboard.general.clearContents()
        guard NSPasteboard.general.setData(data, forType: .png) else {
            lastError = "Couldn’t copy the frame to the clipboard."
            return
        }
        lastError = nil
        statusMessage = "Current frame copied."
    }

    func savePreset(named name: String) {
        let preset = LookPreset(
            name: name,
            style: document.style,
            cursorStyle: document.cursorStyle,
            finish: document.resolvedFinish.preservingProjectState(from: .standard),
            export: document.export
        )
        presets.removeAll { $0.name == name }
        presets.append(preset)
        if persistsPreferences { persistPresets() }
        statusMessage = "Saved the look “\(name)”."
    }

    func applyPreset(_ preset: LookPreset) {
        checkpoint()
        let previousBackground = document.style.background
        document.style = preset.style
        if preset.style.background.kind == .image {
            // A look file cannot reference a private asset in another project.
            document.style.background = previousBackground
        } else {
            document.style.background.imageFile = nil
        }
        document.cursorStyle = preset.cursorStyle
        document.finish = preset.finish.preservingProjectState(from: document.resolvedFinish)
        document.export = preset.export
        statusMessage = "Applied “\(preset.name)”."
    }

    func updateCaption(_ id: UUID, text: String) {
        guard let index = document.captions.firstIndex(where: { $0.id == id }) else { return }
        guard document.captions[index].text != text else { return }
        beginTextChange(.caption(id))
        document.captions[index].text = text
    }

    private func lowDiskSpace() -> Bool {
        let url = projectURL ?? projectsFolder.deletingLastPathComponent()
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let free = values?.volumeAvailableCapacityForImportantUsage else { return false }
        return free < 1_000_000_000
    }

    private func presetURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        let folder = base.appendingPathComponent("Pelora", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("looks.json")
    }

    private func loadPresets() {
        guard let data = try? Data(contentsOf: presetURL()) else { return }
        presets = (try? JSONDecoder().decode([LookPreset].self, from: data)) ?? []
    }

    private func persistPresets() {
        guard let data = try? JSONEncoder().encode(presets) else { return }
        try? data.write(to: presetURL(), options: .atomic)
    }

    @ObservationIgnored private var waveformTask: Task<Void, Never>?

    func refreshWaveform() {
        waveformTask?.cancel()
        guard let projectURL else { waveforms = [:]; return }
        // Each clip uses the corresponding portion of its source waveform. Keep
        // existing peaks when a new recording is appended to a long project.
        let missing = document.takes.filter { waveforms[$0.id] == nil }
        waveformTask = Task { [weak self] in
            for take in missing {
                guard !Task.isCancelled else { return }
                var peaks = TakeWaveform()
                if let mic = take.microphoneFile {
                    peaks.microphone = await WaveformSampler.peaks(url: projectURL.appendingPathComponent(mic), buckets: 4096)
                }
                guard !Task.isCancelled else { return }
                let file = take.systemAudioFile ?? take.screenFile
                peaks.video = await WaveformSampler.peaks(url: projectURL.appendingPathComponent(file), buckets: 4096)
                guard !Task.isCancelled else { return }
                self?.waveforms[take.id] = peaks
            }
        }
    }

    func shortenPauses() {
        let pauses = TranscriptCleanup.longPauses(in: document.captions)
        guard !pauses.isEmpty else {
            statusMessage = "No long pause stood out between caption lines."
            return
        }
        checkpoint()
        let next = document.editTimeline(playhead: playhead) { timeline in
            for pause in pauses.reversed() {
                timeline.cutSource(takeID: pause.takeID, start: pause.start, end: pause.end)
            }
        }
        seek(to: next)
        statusMessage = "Shortened \(pauses.count) pauses."
    }

    func removeFillerLines() {
        let ids = TranscriptCleanup.fillerIDs(in: document.captions)
        guard !ids.isEmpty else {
            statusMessage = "No filler-only caption line stood out."
            return
        }
        checkpoint()
        var cues = document.captions
        let next = document.editTimeline(playhead: playhead) {
            CaptionEditor.applyDeletions(cueIDs: ids, cues: &cues, timeline: &$0)
        }
        document.captions = cues
        seek(to: next)
        statusMessage = "Cut \(ids.count) filler lines."
    }

    @ObservationIgnored private var faceScan: Task<Void, Never>?
    private(set) var faceScanProgress: Double?
    var isScanningFaces: Bool { faceScanProgress != nil }

    func cancelFaceScan() {
        faceScan?.cancel()
        faceScan = nil
        faceScanProgress = nil
    }

    func coverFacesOnTake() {
        guard !busy, !isScanningFaces, let projectURL, let id = selectedClip?.takeID,
              let take = document.take(id: id) else { return }
        stopPlayback()
        lastError = nil
        faceScanProgress = 0
        faceScan = Task { [weak self] in
            guard let self else { return }
            defer {
                if !Task.isCancelled {
                    faceScanProgress = nil
                    faceScan = nil
                }
            }
            do {
                // Masks live in source time and apply to every cut of the take.
                let masks = try await PrivacyScanner.faceMasks(take: take, project: projectURL) { [weak self] fraction in
                    if !Task.isCancelled { self?.faceScanProgress = fraction }
                }
                guard !Task.isCancelled, self.projectURL == projectURL, document.take(id: id) != nil else { return }
                guard !busy, !masks.isEmpty else {
                    statusMessage = busy ? "The film is busy. Scan again." : "No faces found. Existing covers were kept."
                    return
                }
                checkpoint()
                let scanned = Set(masks.map(\.label))
                document.masks.removeAll { $0.takeID == id && scanned.contains($0.label) }
                document.masks.append(contentsOf: masks)
                if !finish.faceBlurTakes.contains(id) { finish.faceBlurTakes.append(id) }
                statusMessage = "Blurred faces across the take. Review the film before sharing."
            } catch {
                guard !Task.isCancelled, self.projectURL == projectURL else { return }
                lastError = "The face scan couldn’t finish. Existing covers were kept."
            }
        }
    }

    func setFaceBlur(_ enabled: Bool) {
        guard !busy, !isScanningFaces, let id = selectedClip?.takeID,
              finish.faceBlurTakes.contains(id) != enabled else { return }
        if enabled && !document.masks.contains(where: { $0.takeID == id && ($0.label == "face" || $0.label == "face-camera") }) {
            coverFacesOnTake()
            return
        }
        checkpoint()
        if enabled { finish.faceBlurTakes.append(id) }
        else { finish.faceBlurTakes.removeAll { $0 == id } }
    }

    func addManualMask() {
        guard !busy, let moment = document.timeline.locate(outputTime: playhead),
              let take = document.take(id: moment.clip.takeID) else { return }
        checkpoint()
        document.masks.append(
            MaskRegion(
                takeID: moment.clip.takeID,
                sourceStart: max(0, moment.sourceTime - 0.2),
                sourceEnd: min(take.duration, moment.sourceTime + 2.4),
                rect: Rect2(x: 0.3, y: 0.3, width: 0.28, height: 0.12),
                label: "manual",
                blur: true
            )
        )
        inspector = .privacy
        statusMessage = "Added a cover. Move it with the region sliders."
    }

    func savePendingChanges() throws {
        guard projectURL != nil, !document.takes.isEmpty, document != savedDocument else { return }
        try save()
    }

    func openRecent(_ url: URL) {
        guard !busy else { return }
        returnToWindow()
        do {
            if let projectURL, projectURL.standardizedFileURL == url.standardizedFileURL {
                lastError = nil
                showRecorder = false
                return
            }
            // Validate the incoming film first. If saving the existing film
            // fails, its edits and undo history must stay in the editor.
            let next = try ProjectPackage.read(from: url)
            try savePendingChanges()
            stopPlayback()
            resetFilmTools()
            document = next
            savedDocument = next
            undoStack.removeAll()
            redoStack.removeAll()
            inspector = .frame
            showRecorder = false
            lastError = nil
            projectURL = url
            selectedZoomID = nil
            selectedLayoutID = nil
            seek(to: document.resolvedFinish.playhead)
            rememberRecent(url)
            recoverInterruptedTakes()
            refreshWaveform()
            statusMessage = "Opened \(document.name)."
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func rememberRecent(_ url: URL) {
        recentProjects.removeAll { $0 == url }
        recentProjects.insert(url, at: 0)
        if recentProjects.count > 8 { recentProjects = Array(recentProjects.prefix(8)) }
        recentTitles = recentTitles.filter { path, _ in recentProjects.contains { $0.path == path } }
        let title = document.name.trimmingCharacters(in: .whitespacesAndNewlines)
        recentTitles[url.path] = title.isEmpty ? nil : title
        guard persistsPreferences else { return }
        UserDefaults.standard.set(recentTitles, forKey: "pelora.recentTitles")
        UserDefaults.standard.set(recentProjects.map(\.path), forKey: "pelora.recent")
    }

    private func loadRecents() {
        recentTitles = UserDefaults.standard.dictionary(forKey: "pelora.recentTitles") as? [String: String] ?? [:]
        let paths = UserDefaults.standard.stringArray(forKey: "pelora.recent") ?? []
        recentProjects = paths.map { URL(fileURLWithPath: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    func addAnnotation(kind: AnnotationKind) {
        guard let moment = document.timeline.locate(outputTime: playhead) else { return }
        checkpoint()
        var finish = document.resolvedFinish
        finish.annotations.append(
            FilmAnnotation(
                takeID: moment.clip.takeID,
                sourceStart: max(0, moment.sourceTime - 0.1),
                sourceEnd: moment.sourceTime + 2.2,
                kind: kind,
                start: Vec2(x: 0.32, y: 0.38),
                end: Vec2(x: 0.58, y: 0.52),
                text: kind == .label ? "Look here" : ""
            )
        )
        document.finish = finish
        statusMessage = kind == .label ? "Label added." : "Arrow added."
    }

    func extractRawTracks() {
        guard let projectURL else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = "Choose a folder for the raw screen, camera, and audio files."
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        do {
            try FilmMedia.extract(document.takes, from: projectURL, to: folder)
            lastError = nil
            statusMessage = "Raw tracks copied."
        } catch {
            lastError = error.localizedDescription
        }
    }

    func exportPresetFile(_ preset: LookPreset) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(preset.name).peloralook"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            var portable = preset
            portable.finish = preset.finish.preservingProjectState(from: .standard)
            portable.style.background.imageFile = nil
            let data = try JSONEncoder().encode(portable)
            try data.write(to: url, options: .atomic)
            statusMessage = "Look saved as a file."
        } catch {
            lastError = error.localizedDescription
        }
    }

    func importPresetFile() {
        guard !busy else { return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.message = "Choose a Pelora look file."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importLook(at: url)
    }

    func importLook(at url: URL) {
        guard !busy, url.isFileURL else { return }
        do {
            var preset = try JSONDecoder().decode(LookPreset.self, from: Data(contentsOf: url))
            preset.finish = preset.finish.preservingProjectState(from: .standard)
            preset.style.background.imageFile = nil
            presets.removeAll { $0.id == preset.id || $0.name == preset.name }
            presets.append(preset)
            if persistsPreferences { persistPresets() }
            applyPreset(preset)
            lastError = nil
        } catch {
            lastError = "That file is not a Pelora look."
        }
    }

    func applySolidHex() {
        guard let color = HexColor.parse(solidHex) else {
            lastError = "Use a six-digit color such as #C46A3A."
            return
        }
        checkpoint()
        document.style.background.kind = .solid
        document.style.background.solid = color
        lastError = nil
    }

    func applyCaptionHex() {
        guard let color = HexColor.parse(captionHex) else {
            lastError = "Use a six-digit caption color such as #F5F0E6."
            return
        }
        checkpoint()
        var finish = document.resolvedFinish
        finish.captionColor = color
        document.finish = finish
        lastError = nil
    }

    func applyClickHex() {
        guard let color = HexColor.parse(clickHex) else {
            lastError = "Use a six-digit click color such as #C46A3A."
            return
        }
        checkpoint()
        var finish = document.resolvedFinish
        finish.clickTint = color
        document.finish = finish
        lastError = nil
    }

    func applyCursorFillHex() {
        guard let color = HexColor.parse(cursorFillHex) else {
            lastError = "Use a six-digit pointer color such as #FEFDFB."
            return
        }
        checkpoint()
        var finish = document.resolvedFinish
        finish.cursorFill = color
        document.finish = finish
        lastError = nil
    }

    func applyCursorOutlineHex() {
        guard let color = HexColor.parse(cursorOutlineHex) else {
            lastError = "Use a six-digit outline color such as #1A1714."
            return
        }
        checkpoint()
        var finish = document.resolvedFinish
        finish.cursorOutline = color
        document.finish = finish
        lastError = nil
    }

    func toggleShortcut(_ label: String) {
        guard !busy else { return }
        checkpoint()
        if finish.hiddenShortcuts.contains(label) {
            finish.hiddenShortcuts.removeAll { $0 == label }
        } else {
            finish.hiddenShortcuts.append(label)
        }
    }

    func resizeSelectedWindow(_ window: SCWindow, width: Double, height: Double) {
        // Window sizing uses Accessibility. If it is unavailable, the take still records the current size.
        guard PermissionCenter.accessibilityGranted() else {
            statusMessage = "Allow Accessibility to resize the window before recording."
            return
        }
        statusMessage = "Window size \(Int(width))×\(Int(height)) will be used if the app allows it."
        lastError = WindowSizer.resize(window, width: width, height: height)
            ? nil : "Could not resize this window. Try resizing it directly in its app."
    }

    func handleOpenURL(_ url: URL) {
        if url.isFileURL {
            switch url.pathExtension.lowercased() {
            case "pelora": openRecent(url)
            case "peloralook": importLook(at: url)
            default: break
            }
            return
        }
        guard url.scheme == "pelora" else { return }
        switch url.host {
        case "record":
            presentRecorder()
        case "open":
            openProject()
        default:
            break
        }
    }

    func recoverInterruptedTakes() {
        recoveredTakeMessage = nil
        interruptedProjectURL = nil
        let films = (try? FileManager.default.contentsOfDirectory(at: projectsFolder, includingPropertiesForKeys: nil)) ?? []
        let candidates = [projectURL].compactMap { $0 } + films.filter { $0.pathExtension == "pelora" }
        for film in candidates where InterruptedTake.unfinishedMovie(in: film) != nil {
            interruptedProjectURL = film
            recoveredTakeMessage = "Recover the interrupted take in \(film.lastPathComponent)."
            statusMessage = recoveredTakeMessage ?? statusMessage
            return
        }
    }

    func adoptRecoveredTake() {
        Task { await adoptRecoveredTakeNow() }
    }

    func adoptRecoveredTakeNow() async {
        guard !busy else { return }
        guard let target = interruptedProjectURL ?? projectURL else {
            statusMessage = "No interrupted take was found."
            return
        }
        isRecovering = true
        defer { isRecovering = false }
        stopPlayback()
        do {
            let recovered = try await InterruptedTake.recover(in: target)
            var film: ProjectDocument
            if target == projectURL {
                film = document
            } else {
                let manifest = target.appendingPathComponent(ProjectPackage.manifestName)
                // A first recording can be interrupted before the first save.
                if FileManager.default.fileExists(atPath: manifest.path) {
                    film = try ProjectPackage.read(from: target)
                } else {
                    film = ProjectDocument(name: "Recovered film")
                }
                try savePendingChanges()
            }
            // Older versions used a different UUID for the folder and the take.
            if film.take(id: recovered.take.id) == nil,
               !film.takes.contains(where: { $0.screenFile == recovered.take.screenFile }) {
                film.appendRecording(recovered.take)
                var finish = film.resolvedFinish
                finish.playhead = film.timeline.outputStart(ofClipAt: film.timeline.clips.count - 1)
                film.finish = finish
            }
            try writeManifest(film, at: target)
            try recovered.markSaved()
            returnToWindow()
            resetFilmTools()
            undoStack.removeAll()
            redoStack.removeAll()
            projectURL = target
            document = film
            savedDocument = film
            inspector = .frame
            showRecorder = false
            selectedZoomID = nil
            selectedLayoutID = nil
            seek(to: film.resolvedFinish.playhead)
            rememberRecent(target)
            refreshWaveform()
            lastError = nil
            statusMessage = "Recovered the interrupted take."
            recoverInterruptedTakes()
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func lastLookURL(legacy: Bool = false) -> URL {
        presetURL().deletingLastPathComponent().appendingPathComponent(legacy ? "last-look.json" : "last-look-v2.json")
    }

    private func persistLastLook() {
        let preset = LookPreset(
            name: "Last look",
            style: document.style,
            cursorStyle: document.cursorStyle,
            finish: document.resolvedFinish.preservingProjectState(from: .standard),
            export: document.export
        )
        guard let data = try? JSONEncoder().encode(preset) else { return }
        try? data.write(to: lastLookURL(), options: .atomic)
    }

    private func applyLastLookIfEmpty() {
        let legacy = !FileManager.default.fileExists(atPath: lastLookURL().path)
        guard projectURL == nil, document.takes.isEmpty,
              let data = try? Data(contentsOf: lastLookURL(legacy: legacy)),
              let preset = try? JSONDecoder().decode(LookPreset.self, from: data) else { return }
        document.applyLastLook(preset, legacy: legacy)
    }
}

