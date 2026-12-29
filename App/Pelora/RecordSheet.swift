import AVFoundation
import CoreGraphics
import ScreenCaptureKit
import SwiftUI

struct RecordSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var mode = RecordMode.display
    @State private var displayID: CGDirectDisplayID = CGMainDisplayID()
    @State private var windowID: CGWindowID = 0
    @State private var deviceID = ""
    @State private var devices: [AVCaptureDevice] = []
    @State private var microphone = true
    @State private var systemAudio = true
    @State private var camera = false
    @State private var countdown = 3
    @State private var microphoneID = ""
    @State private var microphones: [AVCaptureDevice] = []
    @State private var stereo = false
    @State private var cameraID = ""
    @State private var cameras: [AVCaptureDevice] = []
    @State private var cameraHeight = 720
    @State private var hideDesktop = false
    @State private var excludeNotifications = true
    @State private var showNotes = false
    @State private var audioApp = ""
    @State private var audioApps: [SCRunningApplication] = []
    @State private var areaWidth = 1280.0
    @State private var areaHeight = 720.0
    @State private var useTypedArea = false
    @State private var windowWidth = 1280.0
    @State private var windowHeight = 800.0

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("New take")
                    .font(PeloraTheme.title)
                    .foregroundStyle(PeloraTheme.ink)
                Text("Pelora records the picture without the pointer, then draws the pointer back from its own track.")
                    .font(PeloraTheme.body)
                    .foregroundStyle(PeloraTheme.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                PeloraSegmented(
                    title: "What to record",
                    selection: $mode,
                    options: [
                        (.display, "Display"),
                        (.window, "Window"),
                        (.area, "Area"),
                        (.device, "Device")
                    ]
                )

                if mode == .display {
                    if model.displays.isEmpty {
                        Text("No display is available yet. Allow Screen Recording, then open this sheet again.")
                            .font(PeloraTheme.label)
                            .foregroundStyle(PeloraTheme.mute)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        PeloraMenu(
                            title: "Display",
                            selection: $displayID,
                            options: model.displays.map { ($0.displayID, "Display \($0.displayID)") }
                        )
                    }
                }

                if mode == .area {
                    KitCheckbox(title: "Use a typed size", isOn: $useTypedArea)
                    if useTypedArea {
                        PeloraStepper(title: "Width", value: $areaWidth, range: 320...3840, step: 20)
                        PeloraStepper(title: "Height", value: $areaHeight, range: 240...2160, step: 20)
                    }
                }

                if mode == .window {
                    PeloraStepper(title: "Width", value: $windowWidth, range: 480...3840, step: 20)
                    PeloraStepper(title: "Height", value: $windowHeight, range: 320...2160, step: 20)
                    Button("Resize the chosen window") {
                        model.resizeSelectedWindow(width: windowWidth, height: windowHeight)
                    }
                    .buttonStyle(PeloraButtonStyle())
                    if model.windows.isEmpty {
                        Text("No window is available yet. Allow Screen Recording, then open this sheet again.")
                            .font(PeloraTheme.label)
                            .foregroundStyle(PeloraTheme.mute)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        PeloraMenu(
                            title: "Window",
                            selection: $windowID,
                            options: model.windows.map { ($0.windowID, $0.title ?? "Window") }
                        )
                    }
                }

                if mode == .device {
                    if devices.isEmpty {
                        Text("Connect an iPhone or iPad with a cable. Pelora records the device picture. Taps are not stored, so this take has no pointer track.")
                            .font(PeloraTheme.label)
                            .foregroundStyle(PeloraTheme.mute)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        PeloraMenu(
                            title: "Device",
                            selection: $deviceID,
                            options: devices.map { ($0.uniqueID, $0.localizedName) }
                        )
                    }
                }

                PeloraToggle(title: "Microphone", isOn: $microphone)
                if microphone, !microphones.isEmpty {
                    PeloraMenu(
                        title: "Microphone",
                        selection: $microphoneID,
                        options: microphones.map { ($0.uniqueID, $0.localizedName) }
                    )
                    PeloraToggle(title: "Stereo microphone", isOn: $stereo)
                    Text(String(format: "Level %.0f%%", model.micLevel * 100))
                        .font(PeloraTheme.caption)
                        .foregroundStyle(PeloraTheme.mute)
                }
                PeloraToggle(title: "Sound from this Mac", isOn: $systemAudio)
                if systemAudio, !audioApps.isEmpty {
                    PeloraMenu(
                        title: "Sound from",
                        selection: $audioApp,
                        options: [("", "Every app")] + audioApps.map { ($0.bundleIdentifier, $0.applicationName) }
                    )
                }
                PeloraToggle(title: "Camera", isOn: $camera)
                if camera {
                    if !cameras.isEmpty {
                        PeloraMenu(
                            title: "Camera",
                            selection: $cameraID,
                            options: cameras.map { ($0.uniqueID, $0.localizedName) }
                        )
                    }
                    PeloraMenu(
                        title: "Camera size",
                        selection: $cameraHeight,
                        options: [(720, "720p"), (1080, "1080p"), (2160, "4K")]
                    )
                }
                PeloraToggle(title: "Hide desktop icons", isOn: $hideDesktop)
                PeloraToggle(title: "Leave notifications out", isOn: $excludeNotifications)
                PeloraToggle(title: "Show talking points", isOn: $showNotes)
                PeloraStepperInt(title: "Countdown", value: $countdown, range: 0...5)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
            }
            HStack {
                Button("Cancel") { dismiss() }
                    .buttonStyle(PeloraButtonStyle())
                Spacer()
                Button("Start take") {
                    Task { await start() }
                }
                .buttonStyle(PeloraButtonStyle(kind: .primary, size: .lg))
                .keyboardShortcut(.defaultAction)
                .disabled(!canStart)
                .accessibilityLabel("Start take")
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .frame(width: 460, height: 620)
        .background(PeloraTheme.paper)
        .focusEffectDisabled()
        .task {
            await model.refreshSources()
            if let first = model.displays.first {
                displayID = first.displayID
            }
            if let first = model.windows.first {
                windowID = first.windowID
            }
            devices = DeviceRecorder.connectedDevices()
            if let first = devices.first {
                deviceID = first.uniqueID
            }
            microphones = MicrophoneRecorder.devices()
            if let first = microphones.first {
                microphoneID = first.uniqueID
            }
            cameras = WebcamRecorder.cameras()
            if let first = cameras.first {
                cameraID = first.uniqueID
            }
            if let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) {
                audioApps = content.applications.filter { !$0.applicationName.isEmpty }
            }
        }
    }

    private var canStart: Bool {
        switch mode {
        case .display:
            return model.displays.contains { $0.displayID == displayID }
        case .window:
            return model.windows.contains { $0.windowID == windowID }
        case .area:
            return true
        case .device:
            return devices.contains { $0.uniqueID == deviceID }
        }
    }

    private func start() async {
        let target: CaptureTarget
        switch mode {
        case .display:
            target = .display(displayID)
        case .window:
            target = .window(windowID)
        case .device:
            target = .device(uniqueID: deviceID)
        case .area:
            dismiss()
            if useTypedArea {
                let displayID = model.displays.first?.displayID ?? CGMainDisplayID()
                target = .area(displayID: displayID, rect: CGRect(x: 40, y: 40, width: areaWidth, height: areaHeight))
            } else {
                guard let area = await AreaPicker.pick() else { return }
                target = .area(displayID: area.displayID, rect: area.rect)
            }
            await model.startRecording(options(target: target))
            return
        }
        await model.startRecording(options(target: target))
    }

    private func options(target: CaptureTarget) -> RecordingOptions {
        model.showNotes = showNotes
        var finish = model.document.resolvedFinish
        finish.hideDesktopIcons = hideDesktop
        finish.excludeNotifications = excludeNotifications
        model.document.finish = finish
        return RecordingOptions(
            target: target,
            microphone: microphone,
            systemAudio: systemAudio,
            camera: camera,
            countdown: countdown,
            fps: 60,
            microphoneID: microphoneID.isEmpty ? nil : microphoneID,
            stereoMicrophone: stereo,
            cameraHeight: cameraHeight,
            cameraID: cameraID.isEmpty ? nil : cameraID,
            excludeNotifications: excludeNotifications,
            hideDesktopIcons: hideDesktop,
            audioAppBundleIDs: audioApp.isEmpty ? [] : [audioApp]
        )
    }
}

private enum RecordMode: String, CaseIterable {
    case display, window, area, device
}
