import CoreGraphics
import ScreenCaptureKit
import SwiftUI

struct RecordSheet: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var mode = RecordMode.display
    @State private var displayID: CGDirectDisplayID = CGMainDisplayID()
    @State private var windowID: CGWindowID = 0
    @State private var microphone = true
    @State private var systemAudio = true
    @State private var camera = false
    @State private var countdown = 3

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

            if mode == .window {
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

            Toggle("Microphone", isOn: $microphone)
            Toggle("Sound from this Mac", isOn: $systemAudio)
            Toggle("Camera", isOn: $camera)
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
        }
    }

    private func start() async {
        let target: CaptureTarget
        switch mode {
        case .display:
            target = .display(displayID)
        case .window:
            target = .window(windowID)
        case .area:
            dismiss()
            guard let area = await AreaPicker.pick() else { return }
            target = .area(displayID: area.displayID, rect: area.rect)
            await model.startRecording(
                RecordingOptions(
                    target: target,
                    microphone: microphone,
                    systemAudio: systemAudio,
                    camera: camera,
                    countdown: countdown,
                    fps: 60
                )
            )
            return
        }
        await model.startRecording(
            RecordingOptions(
                target: target,
                microphone: microphone,
                systemAudio: systemAudio,
                camera: camera,
                countdown: countdown,
                fps: 60
            )
        )
    }
}

private enum RecordMode: String, CaseIterable {
    case display, window, area
}
