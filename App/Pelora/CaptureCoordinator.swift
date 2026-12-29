import AppKit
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
}

struct FinishedTake {
    var take: Take
    var directory: URL
}

@MainActor
final class CaptureCoordinator {
    private let screen = ScreenCaptureSession()
    private let cursor = CursorEventRecorder()
    private let camera = WebcamRecorder()
    private let microphone = MicrophoneRecorder()
    private let clock = RecordingClock()
    private(set) var isRecording = false
    private var takeDirectory: URL?
    private var options: RecordingOptions?

    func availableDisplays() async throws -> [SCDisplay] {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        return content.displays
    }

    func availableWindows() async throws -> [SCWindow] {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let bundleID = Bundle.main.bundleIdentifier
        return content.windows.filter { window in
            window.isOnScreen
                && window.frame.width > 80
                && window.frame.height > 80
                && window.title?.isEmpty == false
                && window.owningApplication?.bundleIdentifier != bundleID
        }
    }

    func start(_ options: RecordingOptions, into projectDirectory: URL) async throws {
        self.options = options
        let takeID = UUID()
        let directory = projectDirectory.appendingPathComponent("takes/\(takeID.uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        takeDirectory = directory

        if options.countdown > 0 {
            await CountdownPresenter.run(seconds: options.countdown)
        }

        clock.start()
        let screenURL = directory.appendingPathComponent("screen.mov")
        let systemURL = options.systemAudio ? directory.appendingPathComponent("system.m4a") : nil
        do {
            try await screen.start(
                target: options.target,
                screenURL: screenURL,
                systemAudioURL: systemURL,
                clock: clock,
                fps: options.fps
            )

            let geometry = screen.geometry
            cursor.start(
                clock: clock,
                origin: geometry.origin,
                size: geometry.size
            )

            if options.camera {
                try camera.start(to: directory.appendingPathComponent("camera.mov"), clock: clock)
            }
            if options.microphone {
                try microphone.start(to: directory.appendingPathComponent("microphone.m4a"), clock: clock)
            }
            isRecording = true
        } catch {
            _ = cursor.stop()
            await screen.stop()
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
        if options?.camera == true {
            await camera.stop()
        }
        if options?.microphone == true {
            await microphone.stop()
        }
        guard let directory = takeDirectory else { throw RecorderError.writerFailed }
        let geometry = screen.geometry
        let duration = max(clock.now(), screen.recordedDuration, track.duration, 0.2)
        let take = Take(
            name: name,
            duration: duration,
            pixelWidth: geometry.pixelWidth,
            pixelHeight: geometry.pixelHeight,
            screenFile: relative(directory.appendingPathComponent("screen.mov")),
            cameraFile: options?.camera == true ? relative(directory.appendingPathComponent("camera.mov")) : nil,
            microphoneFile: options?.microphone == true ? relative(directory.appendingPathComponent("microphone.m4a")) : nil,
            systemAudioFile: options?.systemAudio == true ? relative(directory.appendingPathComponent("screen.mov")) : nil,
            cursor: track
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(track)
        try data.write(to: directory.appendingPathComponent("cursor.json"), options: .atomic)
        return FinishedTake(take: take, directory: directory)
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
