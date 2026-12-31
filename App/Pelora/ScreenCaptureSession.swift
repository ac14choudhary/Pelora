import AVFoundation
import CoreMedia
import Foundation
import PeloraCore
import ScreenCaptureKit

enum CaptureTarget: Equatable {
    case shared(SCContentFilter)
    case display(CGDirectDisplayID)
    case window(CGWindowID)
    case area(displayID: CGDirectDisplayID, rect: CGRect)
    case device(uniqueID: String)
}

struct CaptureGeometry {
    var origin: CGPoint
    var size: CGSize
    var pixelWidth: Int
    var pixelHeight: Int
}

/// Live capture rectangle in the same top-left global space as pointer events.
final class CaptureGeometryBox: @unchecked Sendable {
    private let lock = NSLock()
    private var geometry = CaptureGeometry(origin: .zero, size: CGSize(width: 1, height: 1), pixelWidth: 1920, pixelHeight: 1080)

    func replace(_ geometry: CaptureGeometry) {
        lock.lock()
        self.geometry = geometry
        lock.unlock()
    }

    func update(origin: CGPoint, size: CGSize) {
        lock.lock()
        geometry.origin = origin
        geometry.size = CGSize(width: max(size.width, 1), height: max(size.height, 1))
        lock.unlock()
    }

    var current: CaptureGeometry {
        lock.lock()
        defer { lock.unlock() }
        return geometry
    }
}

final class ScreenCaptureSession: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "pelora.screen")
    private(set) var canShowOverlays = false
    private var followsWindow = false
    @MainActor var onStreamStopped: (() -> Void)?
    @MainActor private var stream: SCStream?
    @MainActor var isCapturing: Bool { stream != nil }
    @MainActor private(set) var recordedDuration: Double = 0
    private var writer: MovieWriter?
    private var clock: RecordingClock?
    let geometryBox = CaptureGeometryBox()
    var geometry: CaptureGeometry { geometryBox.current }

    @MainActor
    func start(
        showsCursor: Bool,
        recorderApp: SCRunningApplication?,
        target: CaptureTarget,
        screenURL: URL,
        systemAudioURL: URL?,
        clock: RecordingClock,
        fps: Int,
        excludeNotifications: Bool = true
    ) async throws {
        self.clock = clock
        let filter: SCContentFilter
        var sourceRect: CGRect?
        var pointSize = CGSize(width: 1920, height: 1080)
        var origin = CGPoint.zero

        followsWindow = false
        canShowOverlays = false
        if case .shared(let selection) = target {
            // Do not enumerate unselected windows or reconstruct this grant.
            filter = selection
            followsWindow = selection.style == .window
            canShowOverlays = followsWindow
            pointSize = selection.contentRect.size
            origin = selection.contentRect.origin
            if #available(macOS 15.2, *) {
                if followsWindow, let window = selection.includedWindows.first {
                    origin = window.frame.origin
                } else if let display = selection.includedDisplays.first {
                    origin = display.frame.origin
                }
            }
            guard pointSize.width > 1, pointSize.height > 1 else { throw RecorderError.noDisplay }
        } else {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            let hiddenBundles: Set<String> = excludeNotifications
                ? ["com.apple.notificationcenterui", "com.apple.UserNotificationCenter", "com.apple.controlcenter"]
                : []
            // The controls, camera preview and speaker notes are created after the stream starts.
            // Exclude the process so the filter covers future windows as well.
            let pid = ProcessInfo.processInfo.processIdentifier
            var excludedApps = content.applications.filter {
                $0.processID == pid || $0.bundleIdentifier == Bundle.main.bundleIdentifier ||
                    hiddenBundles.contains($0.bundleIdentifier)
            }
            if let recorderApp, recorderApp.processID == pid, !excludedApps.contains(where: { $0.processID == pid }) {
                excludedApps.append(recorderApp)
            }
            canShowOverlays = excludedApps.contains { $0.processID == pid }

            switch target {
            case .display(let id):
                guard let display = content.displays.first(where: { $0.displayID == id }) else {
                    throw RecorderError.noDisplay
                }
                filter = SCContentFilter(display: display, excludingApplications: excludedApps, exceptingWindows: [])
                pointSize = CGSize(width: display.width, height: display.height)
                origin = display.frame.origin
            case .window(let id):
                followsWindow = true
                guard let window = content.windows.first(where: { $0.windowID == id && $0.isOnScreen && $0.owningApplication?.processID != pid }) else {
                    throw RecorderError.noDisplay
                }
                canShowOverlays = true
                filter = SCContentFilter(desktopIndependentWindow: window)
                pointSize = window.frame.size
                origin = window.frame.origin
            case .area(let displayID, let rect):
                guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
                    throw RecorderError.noDisplay
                }
                filter = SCContentFilter(display: display, excludingApplications: excludedApps, exceptingWindows: [])
                let bounds = CGRect(origin: .zero, size: display.frame.size)
                guard rect.width > 1, rect.height > 1, bounds.contains(rect) else { throw RecorderError.invalidArea }
                sourceRect = rect
                pointSize = rect.size
                let mapped = CaptureMapping.globalOrigin(
                    displayOrigin: Vec2(x: display.frame.origin.x, y: display.frame.origin.y),
                    localRect: Rect2(x: rect.origin.x, y: rect.origin.y, width: rect.width, height: rect.height)
                )
                origin = CGPoint(x: mapped.x, y: mapped.y)
            case .device, .shared:
                throw RecorderError.deviceUnavailable
            }
        }

        let scale = max(CGFloat(filter.pointPixelScale), 1)
        let pixelWidth = max(Int((pointSize.width * scale).rounded()), 2) & ~1
        let pixelHeight = max(Int((pointSize.height * scale).rounded()), 2) & ~1
        geometryBox.replace(CaptureGeometry(origin: origin, size: pointSize, pixelWidth: pixelWidth, pixelHeight: pixelHeight))

        let configuration = SCStreamConfiguration()
        configuration.width = pixelWidth
        configuration.height = pixelHeight
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(fps))
        configuration.queueDepth = 6
        configuration.showsCursor = showsCursor
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.capturesAudio = systemAudioURL != nil
        configuration.sampleRate = 48_000
        configuration.channelCount = 2
        configuration.excludesCurrentProcessAudio = true
        configuration.captureResolution = .best
        if let sourceRect {
            configuration.sourceRect = sourceRect
        }

        writer = try MovieWriter(
            url: screenURL,
            width: pixelWidth,
            height: pixelHeight,
            fps: fps,
            includeAudio: systemAudioURL != nil
        )

        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        if systemAudioURL != nil {
            try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        }
        self.stream = stream
        try await stream.startCapture()
    }

    @MainActor
    func stop() async {
        let active = stream
        stream = nil
        try? await active?.stopCapture()
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume() }
        }
        await writer?.finish(at: clock?.now() ?? 0)
        recordedDuration = writer?.duration ?? 0
        writer = nil
        clock = nil
    }

    // macOS can end a shared take from Control Center. Finalize it just like
    // Finish, ignoring callbacks from streams we already stopped or replaced.
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        let ended = ObjectIdentifier(stream)
        Task { @MainActor in
            guard let active = self.stream, ObjectIdentifier(active) == ended else { return }
            self.stream = nil
            self.onStreamStopped?()
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let clock, !clock.isPaused else { return }
        guard sampleBuffer.isValid else { return }
        switch type {
        case .screen:
            guard isCompleteFrame(sampleBuffer) else { return }
            if followsWindow, let rect = screenRect(sampleBuffer), rect.width > 1, rect.height > 1 {
                geometryBox.update(origin: rect.origin, size: rect.size)
            }
            writer?.appendVideo(sampleBuffer, at: clock.now())
        case .audio:
            writer?.appendAudio(sampleBuffer, at: clock.now())
        default:
            break
        }
    }

    private func isCompleteFrame(_ sampleBuffer: CMSampleBuffer) -> Bool {
        guard
            let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
            let raw = attachments.first?[.status] as? Int,
            let status = SCFrameStatus(rawValue: raw)
        else {
            return true
        }
        return status == .complete
    }

    private func screenRect(_ sampleBuffer: CMSampleBuffer) -> CGRect? {
        guard
            let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
            let value = attachments.first?[.screenRect]
        else {
            return nil
        }
        if let rect = value as? CGRect {
            return rect
        }
        if let dictionary = value as? NSDictionary {
            return CGRect(dictionaryRepresentation: dictionary as CFDictionary)
        }
        return nil
    }
}
