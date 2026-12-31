import AppKit
import AVFoundation
import Foundation
import PeloraCore
import ScreenCaptureKit

struct RecordingOptions {
    var target: CaptureTarget
    var microphone: Bool
    var systemAudio: Bool
    var camera: Bool
    var countdown: Int
    var fps: Int
    var microphoneID: String? = nil
    var stereoMicrophone: Bool = false
    var cameraHeight: Int = 720
    var cameraID: String? = nil
    var excludeNotifications: Bool = true
    var hideDesktopIcons: Bool = false
    var audioAppBundleIDs: [String] = []
}

@MainActor
final class CaptureCoordinator {
    private let screen = ScreenCaptureSession()
    private var recorderApp: SCRunningApplication?
    var onStreamStopped: (() -> Void)? {
        get { screen.onStreamStopped }
        set { screen.onStreamStopped = newValue }
    }
    var canShowOverlays: Bool {
        if case .device = options?.target { return true }
        return screen.canShowOverlays
    }
    var previewScreen: NSScreen? {
        switch options?.target {
        case .display(let id), .area(let id, _):
            return NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id }
        case .window, .shared:
            guard let primary = NSScreen.screens.first else { return nil }
            let geometry = screen.geometry
            let center = CGPoint(x: geometry.origin.x + geometry.size.width / 2,
                                 y: primary.frame.maxY - geometry.origin.y - geometry.size.height / 2)
            return NSScreen.screens.first { $0.frame.contains(center) }
        default: return nil
        }
    }

    func makeCameraPreview(mirrored: Bool) -> AVCaptureVideoPreviewLayer? {
        guard isRecording, options?.camera == true, canShowOverlays else { return nil }
        return camera.makePreview(mirrored: mirrored)
    }

    private let cursor = CursorEventRecorder()
    private let camera = WebcamRecorder()
    private let microphone = MicrophoneRecorder()
    private let device = DeviceRecorder()
    private let appAudio = AppAudioCapture()
    private let clock = RecordingClock()
    private(set) var isRecording = false
    private(set) var recordsSystemPointer = false
    private var activeFolder: RecordingFolder?
    private var options: RecordingOptions?

    /// Resolve all three lists from the same authorization result.
    func sources() async throws -> (displays: [SCDisplay], windows: [SCWindow], apps: [SCRunningApplication]) {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        if let own = content.applications.first(where: { $0.processID == ProcessInfo.processInfo.processIdentifier }) {
            recorderApp = own
        }
        let windows = content.windows.filter { window in
            window.isOnScreen && window.frame.width > 80 && window.frame.height > 80
                && window.title?.isEmpty == false
                && window.owningApplication?.bundleIdentifier != Bundle.main.bundleIdentifier
        }
        var seen = Set<String>()
        let audioApps = content.applications.filter {
            !$0.applicationName.isEmpty && !$0.bundleIdentifier.isEmpty &&
                $0.bundleIdentifier != Bundle.main.bundleIdentifier && seen.insert($0.bundleIdentifier).inserted
        }
        return (content.displays, windows, audioApps)
    }

    func start(_ options: RecordingOptions, into projectDirectory: URL) async throws {
        guard activeFolder == nil else { throw RecorderError.writerFailed }
        let folder = try RecordingFolder(in: projectDirectory)
        activeFolder = folder
        let directory = folder.directory
        self.options = options

        if options.countdown > 0 {
            await CountdownPresenter.run(seconds: options.countdown)
        }

        let screenURL = directory.appendingPathComponent("screen.mov")
        let appAudioOnly = options.systemAudio && !options.audioAppBundleIDs.isEmpty
        let systemURL = options.systemAudio && !appAudioOnly ? directory.appendingPathComponent("screen.mov") : nil
        DesktopChrome.hideIconsIfNeeded(options.hideDesktopIcons)
        clock.start()
        do {
            if case .device = options.target {
                recordsSystemPointer = false
            } else {
                recordsSystemPointer = !cursor.prepare()
            }
            try writeMarker(directory: directory, options: options)
            if case .device(let uniqueID) = options.target {
                try device.start(uniqueID: uniqueID, to: screenURL, clock: clock)
            } else {
                try await screen.start(
                    showsCursor: recordsSystemPointer,
                    recorderApp: recorderApp,
                    target: options.target,
                    screenURL: screenURL,
                    systemAudioURL: systemURL,
                    clock: clock,
                    fps: options.fps,
                    excludeNotifications: options.excludeNotifications
                )
                if !recordsSystemPointer { cursor.start(clock: clock, geometry: screen.geometryBox) }
            }
            if appAudioOnly {
                try await appAudio.start(
                    bundleIDs: options.audioAppBundleIDs,
                    to: directory.appendingPathComponent("system.m4a"),
                    clock: clock
                )
            }

            if options.camera {
                try await camera.start(
                    to: directory.appendingPathComponent("camera.mov"),
                    clock: clock,
                    height: options.cameraHeight,
                    deviceID: options.cameraID
                )
            }
            if options.microphone {
                try microphone.start(
                    to: directory.appendingPathComponent("microphone.m4a"),
                    clock: clock,
                    deviceID: options.microphoneID,
                    stereo: options.stereoMicrophone
                )
            }
            // Control Center may end the screen stream while camera setup is
            // suspended, before the model has entered its recording state.
            if !screen.isCapturing {
                guard case .device = options.target else { throw RecorderError.writerFailed }
            }
            isRecording = true
        } catch {
            _ = await endCapture()
            activeFolder = nil
            // A failed start can still leave playable frames if another input failed.
            if !FileManager.default.fileExists(atPath: screenURL.path) { try? folder.discard() }
            throw error
        }
    }

    func pause() {
        clock.pause()
    }

    func resume() {
        clock.resume()
    }

    var elapsed: Double { clock.now() }
    var isPaused: Bool { clock.isPaused }

    private func endCapture() async -> CursorTrack {
        // Freeze every source at the stop click, before draining any writer.
        clock.pause()
        isRecording = false
        let track = cursor.stop()
        await screen.stop()
        await device.stop()
        await appAudio.stop()
        if options?.camera == true {
            await camera.stop()
        }
        if options?.microphone == true {
            await microphone.stop()
        }
        DesktopChrome.restoreIcons()
        return track
    }

    func discard() async throws {
        guard isRecording, let folder = activeFolder else { throw RecorderError.writerFailed }
        defer { activeFolder = nil }
        _ = await endCapture()
        try folder.discard()
    }

    func stop(name: String) async throws -> FinishedTake {
        guard isRecording, let folder = activeFolder else { throw RecorderError.writerFailed }
        defer { activeFolder = nil }
        let track = await endCapture()
        let directory = folder.directory
        let screenURL = directory.appendingPathComponent("screen.mov")
        guard await InterruptedTake.hasMedia(.video, in: screenURL) else { throw RecorderError.writerFailed }
        let cameraURL = directory.appendingPathComponent("camera.mov")
        let microphoneURL = directory.appendingPathComponent("microphone.m4a")
        let cameraFile = await InterruptedTake.hasMedia(.video, in: cameraURL) ? relative(cameraURL) : nil
        let microphoneFile = await InterruptedTake.hasMedia(.audio, in: microphoneURL) ? relative(microphoneURL) : nil
        let systemURL = options?.audioAppBundleIDs.isEmpty == false ? directory.appendingPathComponent("system.m4a") : screenURL
        let systemAudioFile = await InterruptedTake.hasMedia(.audio, in: systemURL) ? relative(systemURL) : nil
        let geometry = screen.geometry
        let deviceTake = if case .device = options?.target { true } else { false }
        let duration = max(clock.now(), deviceTake ? 0 : screen.recordedDuration, track.duration, 0.2)
        let take = Take(
            id: folder.id,
            name: name,
            duration: duration,
            pixelWidth: deviceTake ? device.pixelWidth : geometry.pixelWidth,
            pixelHeight: deviceTake ? device.pixelHeight : geometry.pixelHeight,
            screenFile: relative(screenURL),
            cameraFile: cameraFile,
            microphoneFile: microphoneFile,
            systemAudioFile: systemAudioFile,
            cursor: track,
            systemPointerInVideo: recordsSystemPointer
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(track)
        try data.write(to: directory.appendingPathComponent("cursor.json"), options: .atomic)
        return FinishedTake(take: take, directory: directory)
    }

    var microphoneLevel: Float { microphone.level }

    private func writeMarker(directory: URL, options: RecordingOptions) throws {
        let marker = [
            "systemPointerInVideo": recordsSystemPointer,
            "camera": options.camera,
            "microphone": options.microphone,
            "systemAudio": options.systemAudio
        ]
        let data = try JSONEncoder().encode(marker)
        try data.write(to: directory.appendingPathComponent(InterruptedTake.markerName), options: .atomic)
    }

    private func relative(_ url: URL) -> String {
        // Paths are stored relative to the project package.
        let parts = url.pathComponents
        if let index = parts.lastIndex(of: "takes") {
            return parts[index...].joined(separator: "/")
        }
        return url.lastPathComponent
    }
}
