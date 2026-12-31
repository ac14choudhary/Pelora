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

struct FinishedTake {
    var take: Take
    var directory: URL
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
    private var takeDirectory: URL?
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
        return (content.displays, windows, content.applications.filter { !$0.applicationName.isEmpty })
    }

    func start(_ options: RecordingOptions, into projectDirectory: URL) async throws {
        self.options = options
        recordsSystemPointer = false
        let takeID = UUID()
        let directory = projectDirectory.appendingPathComponent("takes/\(takeID.uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        takeDirectory = directory

        if options.countdown > 0 {
            await CountdownPresenter.run(seconds: options.countdown)
        }

        clock.start()
        let screenURL = directory.appendingPathComponent("screen.mov")
        let appAudioOnly = options.systemAudio && !options.audioAppBundleIDs.isEmpty
        let systemURL = options.systemAudio && !appAudioOnly ? directory.appendingPathComponent("screen.mov") : nil
        DesktopChrome.hideIconsIfNeeded(options.hideDesktopIcons)
        writeMarker(directory: directory, project: projectDirectory, options: options)
        do {
            if case .device(let uniqueID) = options.target {
                try device.start(uniqueID: uniqueID, to: screenURL, clock: clock)
            } else {
                recordsSystemPointer = !cursor.prepare()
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
            isRecording = true
        } catch {
            DesktopChrome.restoreIcons()
            _ = cursor.stop()
            await screen.stop()
            await device.stop()
            await appAudio.stop()
            if options.camera {
                await camera.stop()
            }
            if options.microphone {
                await microphone.stop()
            }
            isRecording = false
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

    func stop(name: String) async throws -> FinishedTake {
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
        guard let directory = takeDirectory else { throw RecorderError.writerFailed }
        let movie = AVURLAsset(url: directory.appendingPathComponent("screen.mov"))
        guard let tracks = try? await movie.loadTracks(withMediaType: .video), !tracks.isEmpty else {
            throw RecorderError.writerFailed
        }
        var cameraFile: String?
        if options?.camera == true {
            let url = directory.appendingPathComponent("camera.mov")
            if let tracks = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video), !tracks.isEmpty {
                cameraFile = relative(url)
            }
        }
        var microphoneFile: String?
        if options?.microphone == true {
            let url = directory.appendingPathComponent("microphone.m4a")
            if let audio = try? await AVURLAsset(url: url).loadTracks(withMediaType: .audio).first,
               let range = try? await audio.load(.timeRange), range.duration.seconds > 0 {
                microphoneFile = relative(url)
            }
        }
        let geometry = screen.geometry
        let deviceTake = if case .device = options?.target { true } else { false }
        let duration = max(clock.now(), deviceTake ? 0 : screen.recordedDuration, track.duration, 0.2)
        let take = Take(
            name: name,
            duration: duration,
            pixelWidth: deviceTake ? device.pixelWidth : geometry.pixelWidth,
            pixelHeight: deviceTake ? device.pixelHeight : geometry.pixelHeight,
            screenFile: relative(directory.appendingPathComponent("screen.mov")),
            cameraFile: cameraFile,
            microphoneFile: microphoneFile,
            systemAudioFile: systemAudioPath(directory: directory),
            cursor: track,
            systemPointerInVideo: recordsSystemPointer
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(track)
        try data.write(to: directory.appendingPathComponent("cursor.json"), options: .atomic)
        try? FileManager.default.removeItem(at: directory.appendingPathComponent("in-progress.json"))
        return FinishedTake(take: take, directory: directory)
    }

    var microphoneLevel: Float { microphone.level }

    private func writeMarker(directory: URL, project: URL, options: RecordingOptions) {
        let marker: [String: Any] = [
            "project": project.path,
            "camera": options.camera,
            "microphone": options.microphone,
            "systemAudio": options.systemAudio
        ]
        if let data = try? JSONSerialization.data(withJSONObject: marker) {
            try? data.write(to: directory.appendingPathComponent("in-progress.json"), options: .atomic)
        }
    }

    private func systemAudioPath(directory: URL) -> String? {
        guard options?.systemAudio == true else { return nil }
        if let ids = options?.audioAppBundleIDs, !ids.isEmpty {
            return relative(directory.appendingPathComponent("system.m4a"))
        }
        return relative(directory.appendingPathComponent("screen.mov"))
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
