import AVFoundation
import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import ScreenCaptureKit
import OSLog

enum PermissionCenter {
    // Never log names, selections or screen contents.
    static let log = Logger(subsystem: "app.pelora.studio", category: "ScreenAccess")

    /// While the user changes Settings, check for a grant without repeatedly
    /// asking for access. The caller still validates it with ScreenCaptureKit.
    @MainActor
    static func waitForScreenGrant(
        attempts: Int = 45, interval: Duration = .seconds(2),
        check: () -> Bool = screenAccessHint
    ) async -> Bool {
        for _ in 0..<attempts {
            do { try await Task.sleep(for: interval) } catch { return false }
            if Task.isCancelled { return false }
            if check() { return true }
        }
        return false
    }

    static func screenAccessHint() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    static func requestScreenRecording() {
        _ = CGRequestScreenCaptureAccess()
    }

    static func accessibilityGranted() -> Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    static func requestMicrophone() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    static func requestCamera() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .video)
    }

    static func openScreenRecordingSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// The preflight bit is only a hint. A successful ScreenCaptureKit query is
/// authoritative, including immediately after the user returns from Settings.
enum ScreenAccess: Equatable {
    case unchecked, checking, ready, denied
    case unavailable(String)

    func shouldQuery(force: Bool, preflight: Bool) -> Bool {
        force || preflight || self == .ready
    }

    static func discovered(displays: Int) -> Self {
        displays > 0 ? .ready : .unavailable("No active display was found.")
    }

    static func failure(_ error: Error) -> Self {
        let ns = error as NSError
        if ns.domain == SCStreamErrorDomain && ns.code == SCStreamError.Code.userDeclined.rawValue {
            return .denied
        }
        return .unavailable(error.localizedDescription)
    }
}

/// A picker selection is a grant for the chosen content only. Keep its filter
/// intact instead of asking for access to every screen again.
@MainActor
final class SystemSharePicker: NSObject, SCContentSharingPickerObserver {
    // ScreenCaptureKit calls its observer on a framework queue. Hand the
    // unchanged filter off once and use it exclusively on the main actor.
    private struct Selection: @unchecked Sendable { let filter: SCContentFilter }
    private var continuation: CheckedContinuation<Selection?, Error>?

    func choose(window: Bool) async throws -> SCContentFilter? {
        let picker = SCContentSharingPicker.shared
        var configuration = SCContentSharingPickerConfiguration()
        configuration.allowedPickerModes = window ? .singleWindow : .singleDisplay
        configuration.allowsChangingSelectedContent = false
        if let bundle = Bundle.main.bundleIdentifier { configuration.excludedBundleIDs = [bundle] }
        picker.defaultConfiguration = configuration
        picker.add(self)
        picker.isActive = true
        defer {
            picker.remove(self)
        }
        let selection: Selection? = try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            picker.present()
        }
        return selection?.filter
    }

    private func complete(_ result: Result<Selection?, Error>) {
        let pending = continuation
        continuation = nil
        pending?.resume(with: result)
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor in self.complete(.success(nil)) }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
        let selection = Selection(filter: filter)
        Task { @MainActor in self.complete(.success(selection)) }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor in self.complete(.failure(error)) }
    }
}
