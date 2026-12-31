import AVFoundation
import CoreGraphics
import ScreenCaptureKit
import SwiftUI

struct RecordSheet: View {
    @Bindable var model: AppModel

    @State private var mode = RecordMode.display
    @State private var displayID: CGDirectDisplayID = CGMainDisplayID()
    @State private var windowID: CGWindowID = 0
    @State private var deviceID = ""
    @State private var devices: [AVCaptureDevice] = []
    @State private var microphone = false
    @State private var confirmSilentCamera = false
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
    private var audioApps: [SCRunningApplication] { model.audioApps }
    private var soundOptions: [(String, String)] {
        var options = [("", "Every app")] + audioApps.map { ($0.bundleIdentifier, $0.applicationName) }
        if !options.contains(where: { $0.0 == audioApp }) {
            options.append((audioApp, "Unavailable · Choose another"))
        }
        return options
    }
    @State private var areaWidth = 1280.0
    @State private var areaHeight = 720.0
    @State private var useTypedArea = false
    @State private var windowWidth = 1280.0
    @State private var windowHeight = 800.0

    @State private var advanced = false
    private var screen: Bool { model.screenAccess == .ready }
    private var loading: Bool { model.screenAccess == .checking }
    private var needsScreen: Bool { mode != .device && !screen }
    private var usePicker: Bool { needsScreen && (mode == .display || mode == .window) }
    private var startDisabled: Bool {
        if mode != .device && loading { return true }
        if needsScreen && !usePicker { return false }
        return !canStart
    }
    private var primaryTitle: String {
        if model.isStarting { return "Starting…" }
        if loading && mode != .device { return "Checking access…" }
        if usePicker { return mode == .display ? "Choose display & record" : "Choose window & record" }
        if needsScreen { return requested ? "Open Settings" : "Allow screen recording" }
        return mode == .area && !useTypedArea ? "Select area" : "Start recording"
    }
    @State private var pointer = false
    @State private var mic = AVCaptureDevice.authorizationStatus(for: .audio)
    @State private var video = AVCaptureDevice.authorizationStatus(for: .video)
    @AppStorage("requestedScreenRecording") private var requested = false
    @State private var picking = false
    @State private var accessAttempt = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "record.circle.fill").font(.system(size: 23)).foregroundStyle(PeloraTheme.clayInk)
                Text("Record Screen").font(PeloraTheme.title)
                Spacer()
                if model.document.takes.isEmpty {
                    Button("Dashboard", systemImage: "chevron.left") { model.presentDashboard() }
                        .keyboardShortcut(.cancelAction)
                        .toolbarTip("Dashboard", "Return to recent films and video import.", shortcut: "Esc")
                } else {
                    Button("Back to editor") { model.showRecorder = false }
                        .keyboardShortcut(.cancelAction)
                        .toolbarTip("Back to editor", "Return to your film without recording a new take.", shortcut: "Esc")
                }
            }
            .buttonStyle(PeloraButtonStyle(kind: .quiet))
            .frame(height: 40).padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        source(.display, "Display", "display", "Record everything on a chosen display.")
                        source(.window, "Window", "macwindow", "Record a single app window.")
                        source(.area, "Area", "viewfinder", "Record a rectangular part of the screen.")
                        source(.device, "Device", "iphone", "Record the screen of a connected iPhone or iPad.")
                    }
                    target
                    VStack(spacing: 0) {
                        input("Microphone · Your voice", "mic", $microphone)
                            .kitTooltip("Record narration separately from the sounds your Mac plays.")
                        if microphone && mic != .authorized {
                            access("Microphone access", false, mic == .notDetermined ? "Allow" : "Open Settings") {
                                if mic == .notDetermined { requestMicrophone() }
                                else { settings("Microphone") }
                            }.padding(.bottom, 8)
                        }
                        Divider()
                        input("Mac audio · Apps and system", "speaker.wave.2", mode == .device ? .constant(false) : $systemAudio)
                            .disabled(mode == .device)
                        Divider()
                        input("Camera", "video", $camera)
                            .kitTooltip("Record yourself on a separate video track alongside your screen.")
                        if camera { cameraSetup }
                    }
                    .padding(.horizontal, 14).background(PeloraTheme.card, in: RoundedRectangle(cornerRadius: 12))
                    permissions
                    DisclosureGroup("Recording options", isExpanded: $advanced) {
                        VStack(alignment: .leading, spacing: 12) {
                            optionsView
                        }.padding(.vertical, 12)
                    }.font(.system(size: 13, weight: .medium))
                    if model.recoveredTakeMessage != nil {
                        Button("Recover interrupted recording") { model.adoptRecoveredTake() }
                    }

                }.padding(.horizontal, 24).padding(.bottom, 16)
            }
            if let error = model.lastError {
                Text(error).font(PeloraTheme.label).foregroundStyle(PeloraTheme.clayInk)
                    .textSelection(.enabled).padding(.horizontal, 24).padding(.vertical, 8)
            }
            Divider()
            HStack {
                Label(countdown == 0 ? "No countdown" : "\(countdown)s countdown", systemImage: "timer")
                    .foregroundStyle(PeloraTheme.mute)
                Spacer()
                Button {
                    if needsScreen && !usePicker {
                        requestScreen()
                    } else if camera && !microphone {
                        confirmSilentCamera = true
                    } else {
                        beginRecording()
                    }
                } label: {
                    Label(primaryTitle, systemImage: needsScreen && !usePicker ? "lock.open" : "record.circle")
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 18).frame(height: 42)
                    .background(
                        startDisabled ? PeloraTheme.mute : PeloraTheme.lagoon,
                        in: RoundedRectangle(cornerRadius: 10)
                    )
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain).keyboardShortcut(.defaultAction)
                .disabled(startDisabled)
            }.padding(.horizontal, 24).padding(.vertical, 16).background(PeloraTheme.card)
        }
        .disabled(model.isStarting || picking)
        .foregroundStyle(PeloraTheme.ink)
        .tint(PeloraTheme.lagoon)
        .background(PeloraTheme.paper)
        .alert("Record your voice too?", isPresented: $confirmSilentCamera) {
            Button("Turn on microphone") { microphone = true }
            Button("Record without voice") { beginRecording() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your camera is on and your microphone is off. Turn on the microphone, then start recording to include your voice.")
        }
        .onChange(of: microphone) { _, on in
            if on && mic == .notDetermined { requestMicrophone() }
        }
        .onChange(of: camera) { _, on in
            guard on, video == .notDetermined else { return }
            requestCamera()
        }
        .task { await refresh() }
        .task(id: accessAttempt) {
            guard requested || accessAttempt > 0 else { return }
            guard !screen, !picking, !model.busy, mode != .device else { return }
            guard await PermissionCenter.waitForScreenGrant(), !screen, !loading else { return }
            await refresh(force: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            guard !picking, !model.busy else { return }
            Task { await refresh() }
        }
    }

    private func source(_ value: RecordMode, _ title: String, _ icon: String, _ explanation: String) -> some View {
        let active = mode == value
        return Button {
            mode = value
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 20)).frame(height: 24)
                Text(title).font(.system(size: 13, weight: .medium))
            }
            .frame(maxWidth: .infinity).frame(height: 76)
            .foregroundStyle(active ? PeloraTheme.lagoon : PeloraTheme.ink)
            .background(
                active ? PeloraTheme.lagoon.opacity(0.09) : PeloraTheme.card, in: RoundedRectangle(cornerRadius: 12)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12).strokeBorder(
                    active ? PeloraTheme.lagoon : PeloraTheme.line, lineWidth: active ? 2 : 1))
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
            .toolbarTip(title, explanation)
    }

    private func input(_ title: String, _ icon: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            HStack(spacing: 10) {
                Image(systemName: icon).frame(width: 20).foregroundStyle(PeloraTheme.mute)
                Text(title).font(.system(size: 13, weight: .medium))
                Spacer()
                Text(value.wrappedValue ? "On" : "Off").foregroundStyle(PeloraTheme.mute).font(.system(size: 12))
            }
        }.toggleStyle(.switch).frame(height: 42)
    }

    @ViewBuilder private var target: some View {
        if mode == .device {
            if devices.isEmpty {
                Text("Connect an iPhone or iPad with a cable to record its screen.")
            } else {
                PeloraMenu(
                    title: "Device", selection: $deviceID, options: deviceOptions(devices, selected: deviceID))
            }
        } else if loading {
            HStack {
                ProgressView().controlSize(.small)
                Text("Checking screen access…")
            }.frame(height: 32)
        } else if !screen {
            VStack(alignment: .leading, spacing: 6) {
                if case .unavailable(let message) = model.screenAccess {
                    Text(message).foregroundStyle(PeloraTheme.clayInk)
                }
                if usePicker {
                    Text("Record once with the macOS picker").font(.system(size: 13, weight: .semibold))
                    Text(mode == .window
                         ? "Choose a window below. Recording starts after you confirm it in macOS."
                         : "Choose a display below. Finish from the Pelora menu bar icon or press ⌃⌥⌘R. The floating bar stays hidden.")
                } else {
                    Text("Allow screen recording below to select an area.")
                }
            }
            .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12).background(PeloraTheme.card, in: RoundedRectangle(cornerRadius: 12))
        } else if mode == .area {
            Text(
                useTypedArea
                    ? "Fixed area at (40, 40) on the first display."
                    : "Drag a rectangle after clicking Select area. Press Esc to cancel.")
        } else if mode == .display {
            if model.displays.isEmpty {
                Button("Refresh displays") { Task { await refresh() } }
            } else {
                PeloraMenu(
                    title: "Display", selection: $displayID,
                    options: model.displays.map { d in
                        let name =
                            NSScreen.screens.first {
                                ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID)
                                    == d.displayID
                            }?.localizedName ?? "Display \(d.displayID)"
                        return (d.displayID, "\(name) · \(d.width) × \(d.height)")
                    })
            }
        } else if model.windows.isEmpty {
            Button("Refresh windows") { Task { await refresh() } }
        } else {
            PeloraMenu(
                title: "Window", selection: $windowID,
                options: model.windows.map {
                    ($0.windowID, ($0.owningApplication?.applicationName ?? "App") + " — " + ($0.title ?? "Window"))
                })
        }
    }

    private func requestScreen() {
        accessAttempt += 1
        if requested {
            PermissionCenter.openScreenRecordingSettings()
        } else {
            requested = true
            PermissionCenter.requestScreenRecording()
            Task { await refresh(force: true) }
        }
    }

    private func startWithPicker() async {
        guard !picking, !model.busy else { return }
        picking = true
        defer {
            SCContentSharingPicker.shared.isActive = false
            picking = false
        }
        model.lastError = nil
        do {
            guard let filter = try await SystemSharePicker().choose(window: mode == .window) else { return }
            let chosen = options(target: .shared(filter))
            if filter.style == .display { model.showNotes = false }
            await model.startRecording(chosen)
        } catch {
            model.lastError = "Couldn’t open the macOS picker. \(error.localizedDescription)"
        }
    }

    private func settings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + pane) {
            NSWorkspace.shared.open(url)
        }
    }

    private func access(_ name: String, _ ready: Bool, _ action: String, run: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: ready ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(ready ? PeloraTheme.lagoon : PeloraTheme.mute)
            Text(name)
            Spacer()
            if ready {
                Text("Allowed").foregroundStyle(PeloraTheme.lagoon)
            } else {
                Button(action, action: run).buttonStyle(.link)
            }
        }.font(.system(size: 12)).frame(height: 22)
    }

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Permissions").font(.system(size: 13, weight: .semibold)).frame(height: 18)
            if mode != .device {
                HStack(spacing: 12) {
                    access("Screen & System Audio Recording", screen, requested ? "Open Settings" : "Allow") { requestScreen() }
                    if !screen {
                        Button("Check again") {
                            requested = true
                            accessAttempt += 1
                            Task { await refresh(force: true) }
                        }
                        .buttonStyle(.link).font(PeloraTheme.label).disabled(loading)
                    }
                }
                if !screen && !loading && (requested || model.screenAccess == .denied) {
                    HStack(spacing: 8) {
                        Text("Already on? Select Pelora in Settings and click −. Use + to add this copy, then quit and reopen Pelora.")
                            .font(PeloraTheme.label).fixedSize(horizontal: false, vertical: true)
                        Button("Show app") { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
                            .buttonStyle(.link).font(PeloraTheme.label)
                    }.padding(.bottom, 4)
                }
                access("Accessibility · Editable pointer and clicks", pointer, "Open Settings") {
                    PermissionCenter.requestAccessibility()
                    settings("Accessibility")
                }
            }
        }
    }

    @ViewBuilder private var cameraSetup: some View {
        if video != .authorized {
            access("Camera access", false, video == .notDetermined ? "Allow" : "Open Settings") {
                if video == .notDetermined {
                    requestCamera()
                } else {
                    settings("Camera")
                }
            }.padding(.bottom, 10)
        } else if cameras.isEmpty {
            HStack {
                Text("Connect a camera to record yourself.").font(PeloraTheme.label)
                Spacer()
                Button("Check again") { refreshCameras() }.buttonStyle(.link)
            }.padding(.bottom, 10)
        } else if usePicker && mode == .display {
            Text("Your camera will record. Choose Window or allow screen recording in Settings to see a live preview.")
                .font(PeloraTheme.label).foregroundStyle(PeloraTheme.mute)
                .fixedSize(horizontal: false, vertical: true).padding(.bottom, 12)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Toggle(isOn: $model.showCameraPreview) {
                    HStack {
                        Text("Show live preview").font(PeloraTheme.section)
                        Spacer()
                    }
                }
                .toggleStyle(.switch)
                .frame(height: 24)
                Text(model.showCameraPreview
                     ? "Drag the preview while you record. Edit its position in Camera afterward."
                     : "Your camera still records. Show the preview from Pelora in the menu bar.")
                    .font(PeloraTheme.label).foregroundStyle(PeloraTheme.mute)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 30).padding(.bottom, 12)
        }
    }

    private func requestMicrophone() {
        Task {
            _ = await PermissionCenter.requestMicrophone()
            await refresh()
        }
    }

    private func beginRecording() {
        guard !model.busy, !picking else { return }
        if microphone, !microphoneID.isEmpty, !microphones.contains(where: { $0.uniqueID == microphoneID }) {
            advanced = true
            model.lastError = RecorderError.microphoneUnavailable.localizedDescription
            return
        }
        if camera, !cameras.contains(where: { $0.uniqueID == cameraID }) {
            advanced = true
            model.lastError = RecorderError.cameraUnavailable.localizedDescription
            return
        }
        // Losing access to an app must not silently switch capture to every app.
        if mode != .device, systemAudio, !audioApp.isEmpty,
           usePicker || !audioApps.contains(where: { $0.bundleIdentifier == audioApp }) {
            advanced = true
            model.lastError = RecorderError.audioAppUnavailable.localizedDescription
            return
        }
        Task {
            if usePicker { await startWithPicker() }
            else { await start() }
        }
    }

    private func requestCamera() {
        Task {
            _ = await PermissionCenter.requestCamera()
            video = AVCaptureDevice.authorizationStatus(for: .video)
            refreshCameras()
        }
    }

    private func deviceOptions(_ sources: [AVCaptureDevice], selected: String) -> [(String, String)] {
        var options = sources.map { ($0.uniqueID, $0.localizedName) }
        if !selected.isEmpty, !sources.contains(where: { $0.uniqueID == selected }) {
            options.insert((selected, "Disconnected · Choose another"), at: 0)
        }
        return options
    }

    private func refreshCameras() {
        cameras = WebcamRecorder.cameras()
        if cameraID.isEmpty { cameraID = cameras.first?.uniqueID ?? "" }
    }

    @ViewBuilder private var optionsView: some View {
        if mode == .area {
            KitCheckbox(title: "Use a typed size", isOn: $useTypedArea)
            if useTypedArea {
                PeloraStepper(title: "Width", value: $areaWidth, range: 320...3840, step: 20)
                PeloraStepper(title: "Height", value: $areaHeight, range: 240...2160, step: 20)
            }
        }
        if mode == .window && screen {
            PeloraStepper(title: "Width", value: $windowWidth, range: 480...3840, step: 20)
            PeloraStepper(title: "Height", value: $windowHeight, range: 320...2160, step: 20)
            Button("Resize the chosen window") {
                guard let window = model.windows.first(where: { $0.windowID == windowID }) else { return }
                model.resizeSelectedWindow(window, width: windowWidth, height: windowHeight)
            }.disabled(!pointer || model.windows.isEmpty)
        }
        if microphone, !microphones.isEmpty {
            PeloraMenu(
                title: "Microphone",
                selection: $microphoneID,
                options: deviceOptions(microphones, selected: microphoneID)
            )
            PeloraToggle(title: "Stereo microphone", isOn: $stereo)
        }
        if mode != .device, systemAudio, !audioApps.isEmpty || !audioApp.isEmpty {
            PeloraMenu(
                title: "Sound from",
                selection: $audioApp,
                options: soundOptions
            )
        }
        if camera {
            if !cameras.isEmpty {
                PeloraMenu(
                    title: "Camera",
                    selection: $cameraID,
                    options: deviceOptions(cameras, selected: cameraID)
                )
            }
            PeloraMenu(
                title: "Camera size",
                selection: $cameraHeight,
                options: [(720, "720p"), (1080, "1080p"), (2160, "4K")]
            )
        }
        if !usePicker || mode == .window {
            PeloraToggle(title: "Show floating controls", isOn: $model.showRecordingControls)
        }
        if !model.showRecordingControls && !(usePicker && mode == .display) {
            Text("Use Pelora in the menu bar to pause, finish or bring back the controls.")
                .font(PeloraTheme.label).foregroundStyle(PeloraTheme.mute).fixedSize(horizontal: false, vertical: true)
        }
        PeloraToggle(title: "Hide desktop icons", isOn: mode == .device || mode == .window ? .constant(false) : $hideDesktop)
            .disabled(mode == .device || mode == .window)
        if !usePicker {
            PeloraToggle(title: "Leave notifications out", isOn: $excludeNotifications)
        }
        if !usePicker || mode == .window {
            PeloraToggle(title: "Show talking points", isOn: $showNotes)
        }
        PeloraStepperInt(title: "Countdown", value: $countdown, range: 0...5)

    }

    private func refresh(force: Bool = false) async {
        guard !picking && !model.busy else { return }
        pointer = PermissionCenter.accessibilityGranted()
        mic = AVCaptureDevice.authorizationStatus(for: .audio)
        video = AVCaptureDevice.authorizationStatus(for: .video)
        devices = DeviceRecorder.connectedDevices()
        microphones = MicrophoneRecorder.devices()
        refreshCameras()
        if deviceID.isEmpty { deviceID = devices.first?.uniqueID ?? "" }
        if microphoneID.isEmpty {
            microphoneID = AVCaptureDevice.default(for: .audio)?.uniqueID ?? ""
        }
        await model.refreshSources(force: force || requested)
        guard !Task.isCancelled, !loading else { return }
        if !model.displays.contains(where: { $0.displayID == displayID }) {
            displayID = model.displays.first?.displayID ?? 0
        }
        if !model.windows.contains(where: { $0.windowID == windowID }) { windowID = model.windows.first?.windowID ?? 0 }
    }

    private var canStart: Bool {
        if microphone && mic != .authorized || camera && (video != .authorized || cameras.isEmpty) { return false }
        if usePicker { return true }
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
            picking = true
            defer { picking = false }
            if useTypedArea {
                let displayID = model.displays.first?.displayID ?? CGMainDisplayID()
                target = .area(displayID: displayID, rect: CGRect(x: 40, y: 40, width: areaWidth, height: areaHeight))
            } else {
                model.mainWindow?.orderOut(nil)
                guard let area = await AreaPicker.pick() else {
                    model.mainWindow?.makeKeyAndOrderFront(nil)
                    return
                }
                target = .area(displayID: area.displayID, rect: area.rect)
            }
            await model.startRecording(options(target: target))
            if !model.isRecording { model.mainWindow?.makeKeyAndOrderFront(nil) }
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
            systemAudio: systemAudio && mode != .device,
            camera: camera,
            countdown: countdown,
            fps: 60,
            microphoneID: microphoneID.isEmpty ? nil : microphoneID,
            stereoMicrophone: stereo,
            cameraHeight: cameraHeight,
            cameraID: cameraID.isEmpty ? nil : cameraID,
            excludeNotifications: excludeNotifications,
            hideDesktopIcons: hideDesktop && (mode == .display || mode == .area),
            audioAppBundleIDs: systemAudio && mode != .device && !audioApp.isEmpty ? [audioApp] : []
        )
    }
}

private enum RecordMode: String, CaseIterable {
    case display, window, area, device
}
