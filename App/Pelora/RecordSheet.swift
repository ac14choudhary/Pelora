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
        VStack(alignment: .leading, spacing: 16) {
            Text("New take")
                .font(.system(size: 24, weight: .semibold, design: .serif))
            Text("Pelora records the picture without the pointer, then draws the pointer back from its own track.")
                .font(.system(size: 13))
                .foregroundStyle(PeloraTheme.mute)

            Picker("What to record", selection: $mode) {
                Text("Display").tag(RecordMode.display)
                Text("Window").tag(RecordMode.window)
                Text("Area").tag(RecordMode.area)
                Text("Device").tag(RecordMode.device)
            }
            .pickerStyle(.segmented)

            if mode == .display {
                if model.displays.isEmpty {
                    Text("No display is available yet. Allow Screen Recording, then open this sheet again.")
                        .font(.system(size: 12))
                        .foregroundStyle(PeloraTheme.mute)
                } else {
                    Picker("Display", selection: $displayID) {
                        ForEach(model.displays, id: \.displayID) { display in
                            Text("Display \(display.displayID)").tag(display.displayID)
                        }
                    }
                }
            }

            if mode == .area {
                Toggle("Use a typed size", isOn: $useTypedArea)
                if useTypedArea {
                    Stepper("Width \(Int(areaWidth))", value: $areaWidth, in: 320...3840, step: 20)
                    Stepper("Height \(Int(areaHeight))", value: $areaHeight, in: 240...2160, step: 20)
                }
            }

            if mode == .window {
                Stepper("Width \(Int(windowWidth))", value: $windowWidth, in: 480...3840, step: 20)
                Stepper("Height \(Int(windowHeight))", value: $windowHeight, in: 320...2160, step: 20)
                Button("Resize the chosen window") {
                    model.resizeSelectedWindow(width: windowWidth, height: windowHeight)
                }
                if model.windows.isEmpty {
                    Text("No window is available yet. Allow Screen Recording, then open this sheet again.")
                        .font(.system(size: 12))
                        .foregroundStyle(PeloraTheme.mute)
                } else {
                    Picker("Window", selection: $windowID) {
                        ForEach(model.windows, id: \.windowID) { window in
                            Text(window.title ?? "Window").tag(window.windowID)
                        }
                    }
                }
            }

            if mode == .device {
                if devices.isEmpty {
                    Text("Connect an iPhone or iPad with a cable. Pelora records the device picture. Taps are not stored, so this take has no pointer track.")
                        .font(.system(size: 12))
                        .foregroundStyle(PeloraTheme.mute)
                } else {
                    Picker("Device", selection: $deviceID) {
                        ForEach(devices, id: \.uniqueID) { device in
                            Text(device.localizedName).tag(device.uniqueID)
                        }
                    }
                }
            }

            Toggle("Microphone", isOn: $microphone)
            if microphone, !microphones.isEmpty {
                Picker("Microphone", selection: $microphoneID) {
                    ForEach(microphones, id: \.uniqueID) { device in
                        Text(device.localizedName).tag(device.uniqueID)
                    }
                }
                Toggle("Stereo microphone", isOn: $stereo)
                Text(String(format: "Level %.0f%%", model.micLevel * 100))
                    .font(.system(size: 12))
                    .foregroundStyle(PeloraTheme.mute)
            }
            Toggle("Sound from this Mac", isOn: $systemAudio)
            if systemAudio, !audioApps.isEmpty {
                Picker("Sound from", selection: $audioApp) {
                    Text("Every app").tag("")
                    ForEach(audioApps, id: \.bundleIdentifier) { app in
                        Text(app.applicationName).tag(app.bundleIdentifier)
                    }
                }
            }
            Toggle("Camera", isOn: $camera)
            if camera {
                if !cameras.isEmpty {
                    Picker("Camera", selection: $cameraID) {
                        ForEach(cameras, id: \.uniqueID) { device in
                            Text(device.localizedName).tag(device.uniqueID)
                        }
                    }
                }
                Picker("Camera size", selection: $cameraHeight) {
                    Text("720p").tag(720)
                    Text("1080p").tag(1080)
                    Text("4K").tag(2160)
                }
            }
            Toggle("Hide desktop icons", isOn: $hideDesktop)
            Toggle("Leave notifications out", isOn: $excludeNotifications)
            Toggle("Show talking points", isOn: $showNotes)
            Stepper("Countdown \(countdown)s", value: $countdown, in: 0...5)

            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Start take") {
                    Task { await start() }
                }
                .buttonStyle(PeloraPrimaryButton())
                .keyboardShortcut(.defaultAction)
                .disabled(!canStart)
            }
        }
        .padding(24)
        .frame(width: 440)
        .background(PeloraTheme.paper)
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
