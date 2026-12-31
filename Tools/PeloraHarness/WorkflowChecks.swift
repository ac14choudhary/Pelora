import AppKit
import Foundation
import PeloraCore

extension PeloraHarness {
    @MainActor
    static func workflowChecks(root: URL, movie: URL, audio: URL) async throws -> [[String: Any]] {
        var checks: [[String: Any]] = []
        func check(_ feature: String, _ ok: Bool) {
            checks.append(["feature": feature, "ok": ok])
        }
        let files = FileManager.default
        let library = root.appendingPathComponent("Workflows-\(UUID())", isDirectory: true)
        try files.createDirectory(at: library, withIntermediateDirectories: true)
        let model = AppModel(persistsPreferences: false, projectsFolder: library)
        await model.importVideos([movie, movie])
        guard let first = model.projectURL else { throw HarnessError("Workflow import failed") }
        let second = library.appendingPathComponent("Second.pelora")
        try files.copyItem(at: first, to: second)
        let originalName = model.document.name
        model.renameFilm("R")
        model.renameFilm("Remember me")
        model.undo()
        let reverted = model.document.name == originalName
        model.redo()
        check("Undo and redo group title typing into a single edit", reverted && model.document.name == "Remember me")
        let takeID = model.document.takes[0].id
        let cue = CaptionCue(takeID: takeID, sourceStart: 0, sourceEnd: 0.5, text: "Test")
        model.document.captions = [cue]
        model.updateCaption(cue.id, text: "Title")
        model.undo()
        check("Caption undo preserves earlier film edits", model.document.captions.first?.text == "Test" && model.document.name == "Remember me")
        let oldTint = model.finish.clickTint
        model.clickHex = "#0B4191"
        model.applyClickHex()
        let changed = model.finish.clickTint != oldTint
        model.undo()
        check("Click color can be undone", changed && model.finish.clickTint == oldTint)
        model.showsInspector = false
        model.addManualMask()
        check("Adding a cover reveals Privacy", model.inspector == .privacy && model.showsInspector &&
              model.document.masks.last?.sourceEnd == model.document.takes[0].duration)
        model.undo()
        model.document.name = "Remember me"
        model.seek(to: 1)
        model.splitAtPlayhead()
        model.openRecent(first)
        check("Reopening the current film keeps unsaved edits and undo", model.canUndo && model.document.name == "Remember me")
        model.handleOpenURL(second)
        let saved = try ProjectPackage.read(from: first)
        check("Opening another film saves pending edits and switches undo history",
              saved.name == "Remember me" && saved.timeline.clips.count == 3 &&
              model.projectURL == second && !model.canUndo && model.document.timeline.clips.count == 2)

        model.checkpoint()
        model.document.name = "Still editing"
        model.openRecent(library.appendingPathComponent("Missing.pelora"))
        check("Opening a missing film leaves the editor intact",
              model.document.name == "Still editing" && model.projectURL == second && model.canUndo && model.lastError != nil)
        let blocked = library.appendingPathComponent("Blocked.pelora")
        try Data("blocked".utf8).write(to: blocked)
        model.projectURL = blocked
        model.openRecent(first)
        check("A failed save cancels a film switch", model.projectURL == blocked && model.document.name == "Still editing" && model.canUndo)
        model.projectURL = second
        try model.savePendingChanges()
        let persisted = try ProjectPackage.read(from: second)
        check("Saving pending changes preserves the updated title", persisted.name == "Still editing")
        model.openRecent(first)

        let extraction = library.appendingPathComponent("Extracted", isDirectory: true)
        try files.createDirectory(at: extraction, withIntermediateDirectories: true)
        let prior = extraction.appendingPathComponent("screen/imported.mov")
        try files.createDirectory(at: prior.deletingLastPathComponent(), withIntermediateDirectories: true)
        let sentinel = Data("Keep this file".utf8)
        try sentinel.write(to: prior)
        try FilmMedia.extract(model.document.takes, from: first, to: extraction)
        let folders = try files.contentsOfDirectory(atPath: extraction.path)
        let untouched = try Data(contentsOf: prior)
        let distinct = try ["screen 2", "screen 3"].allSatisfy {
            try Data(contentsOf: extraction.appendingPathComponent($0 + "/imported.mov")) == Data(contentsOf: movie)
        }
        check("Same-name takes extract separately without overwriting existing files", folders.count == 3 && untouched == sentinel && distinct)

        let track = try FilmMedia.add(audio, to: first, folder: "music")
        let stored = first.appendingPathComponent(track)
        let copied = try FilmMedia.add(stored, to: first, folder: "music")
        let originalExists = try Data(contentsOf: stored) == Data(contentsOf: audio)
        check("Reusing music from the project never deletes its source", originalExists && track != copied)
        model.finish.musicFile = copied
        model.removeMusic()
        let removed = model.finish.musicFile == nil
        model.undo()
        check("Removing music is reversible", removed && model.finish.musicFile == copied)
        model.toggleShortcut("⌘K")
        let hidden = model.finish.hiddenShortcuts.contains("⌘K")
        model.toggleShortcut("⌘K")
        let shown = !model.finish.hiddenShortcuts.contains("⌘K")
        model.undo()
        check("Hidden keyboard shortcuts can be restored and undone", hidden && shown && model.finish.hiddenShortcuts.contains("⌘K"))

        model.document.export.longEdge = 640
        model.document.style.background.kind = .image
        model.document.style.background.imageFile = try FilmMedia.add(root.appendingPathComponent("source.png"), to: first, folder: "backgrounds")
        let composed = ExportService.renderFrame(document: model.document, projectDirectory: first,
                                                time: model.playhead, canvas: CGSize(width: 640, height: 360), sampler: MediaSampler())
        let copy = model.currentFrame()
        check("Copy frame includes the project background at export resolution",
              copy?.width == 640 && copy.map(rgba) == composed.map(rgba))

        guard let id = model.selectedClip?.takeID else { throw HarnessError("No selected clip") }
        let mask = MaskRegion(takeID: id, sourceStart: 0, sourceEnd: 1,
                              rect: Rect2(x: 0.2, y: 0.1, width: 0.2, height: 0.2), label: "face", blur: true)
        model.document.masks.append(mask)
        model.setFaceBlur(true)
        model.coverFacesOnTake()
        let blockedDuringScan = !model.canExport && model.isScanningFaces
        model.cancelFaceScan()
        await Task.yield()
        check("Cancelling face recognition preserves covers and unlocks export",
              blockedDuringScan && model.canExport && model.document.masks.contains(mask) && model.finish.faceBlurTakes.contains(id))
        model.document.takes[0].screenFile = "absent.mov"
        model.coverFacesOnTake()
        while model.isScanningFaces { try await Task.sleep(for: .milliseconds(10)) }
        check("A failed scanner leaves the original face covers in place",
              model.lastError != nil && model.document.masks.contains(mask) && model.canExport)
        model.document.takes[0].screenFile = saved.takes[0].screenFile
        model.setFaceBlur(false)
        model.undo()
        check("Undo restores face blur in one step", model.finish.faceBlurTakes.contains(id))

        let interrupted = library.appendingPathComponent("Interrupted.pelora", isDirectory: true)
        let folder = interrupted.appendingPathComponent("takes/" + UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        try files.copyItem(at: movie, to: folder.appendingPathComponent("screen.mov"))
        try files.copyItem(at: audio, to: folder.appendingPathComponent("microphone.m4a"))
        let marker = folder.appendingPathComponent(InterruptedTake.markerName)
        try Data("{}".utf8).write(to: marker)
        model.recoverInterruptedTakes()
        await model.adoptRecoveredTakeNow()
        let recovered = try ProjectPackage.read(from: interrupted)
        check("Recovering a first take without a manifest saves before clearing its marker",
              recovered.takes.count == 1 && recovered.takes.first?.microphoneFile != nil &&
              !files.fileExists(atPath: marker.path) && model.recoveredTakeMessage == nil)
        try Data("{}".utf8).write(to: marker)
        model.recoverInterruptedTakes()
        await model.adoptRecoveredTakeNow()
        check("Retrying a saved recovery does not duplicate clips", model.document.timeline.clips.count == 1 && !files.fileExists(atPath: marker.path))
        return checks
    }
}
