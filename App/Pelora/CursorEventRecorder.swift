import AppKit
import CoreGraphics
import Foundation
import PeloraCore

/// Records pointer motion, clicks, and shortcut chords. Ordinary typing is
/// stored as timing only, so the film can zoom or speed up without keeping text.
final class CursorEventRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [CursorSample] = []
    private var clicks: [ClickEvent] = []
    private var keys: [KeyEvent] = []
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var clock: RecordingClock?
    private var geometry: CaptureGeometryBox?
    private var heartbeat: Timer?
    private var draggingControls = false
    private var leftDown = false
    private var rightDown = false

    /// Decide before the first frame whether ScreenCaptureKit should include the
    /// system pointer. A failed tap must never produce a single frozen sample.
    @MainActor
    func prepare() -> Bool {
        guard PermissionCenter.accessibilityGranted() else { return false }
        installTap()
        guard let tap, CGEvent.tapIsEnabled(tap: tap) else {
            _ = stop()
            return false
        }
        return true
    }

    @MainActor
    func start(clock: RecordingClock, geometry: CaptureGeometryBox) {
        guard tap != nil else { return }
        self.clock = clock
        self.geometry = geometry
        draggingControls = false
        leftDown = false
        rightDown = false
        appendPointerSample()
        // Anchor pauses in movement so interpolation does not move the pointer
        // across a long idle interval. The tap and timer run on the same loop.
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            guard let self, let tap = self.tap, CGEvent.tapIsEnabled(tap: tap) else { return }
            self.appendPointerSample()
        }
        heartbeat = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @MainActor
    func stop() -> CursorTrack {
        heartbeat?.invalidate()
        heartbeat = nil
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        tap = nil
        runLoopSource = nil
        clock = nil
        geometry = nil
        lock.lock()
        defer { lock.unlock() }
        let track = CursorTrack(samples: samples, clicks: clicks, keys: keys)
        samples = []
        clicks = []
        keys = []
        return track
    }

    private func installTap() {
        let types: [CGEventType] = [
            .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
            .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
            .otherMouseDown, .otherMouseUp, .keyDown
        ]
        let mask = types.reduce(CGEventMask(0)) { partial, type in
            partial | (CGEventMask(1) << CGEventMask(type.rawValue))
        }

        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let recorder = Unmanaged<CursorEventRecorder>.fromOpaque(userInfo).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                recorder.reenableTap()
                return Unmanaged.passUnretained(event)
            }
            recorder.handle(type: type, event: event)
            return Unmanaged.passUnretained(event)
        }

        let pointer = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: pointer
        ) else {
            return
        }
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func reenableTap() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
    }

    // Both the event tap and the heartbeat are installed on the main run loop.
    private func overControls(_ point: CGPoint) -> Bool {
        MainActor.assumeIsolated {
            RecordingHUD.shared.contains(eventPoint: point) || LiveCameraPanel.shared.contains(eventPoint: point) ||
                SpeakerNotesPanel.shared.contains(eventPoint: point)
        }
    }

    private func handle(type: CGEventType, event: CGEvent) {
        if type == .leftMouseDown { draggingControls = overControls(event.location) }
        defer { if type == .leftMouseUp { draggingControls = false } }
        guard let clock, !clock.isPaused else {
            // A release while paused must not leave the pointer pressed on resume.
            if type == .leftMouseUp { leftDown = false }
            if type == .rightMouseUp { rightDown = false }
            return
        }
        switch type {
        case .leftMouseDown:
            leftDown = true
            recordClick(button: .left, isDown: true, event: event, clock: clock)
        case .leftMouseUp:
            leftDown = false
            recordClick(button: .left, isDown: false, event: event, clock: clock)
        case .rightMouseDown:
            rightDown = true
            recordClick(button: .right, isDown: true, event: event, clock: clock)
        case .rightMouseUp:
            rightDown = false
            recordClick(button: .right, isDown: false, event: event, clock: clock)
        case .otherMouseDown:
            recordClick(button: .middle, isDown: true, event: event, clock: clock)
        case .otherMouseUp:
            recordClick(button: .middle, isDown: false, event: event, clock: clock)
        case .keyDown:
            recordKey(event: event, clock: clock)
        default:
            appendPointerSample(event: event, clock: clock)
        }
    }

    private func appendPointerSample(event: CGEvent? = nil, clock: RecordingClock? = nil) {
        let clock = clock ?? self.clock
        guard let clock, !clock.isPaused else { return }
        guard let location = event?.location ?? CGEvent(source: nil)?.location,
              let bounds = geometry?.current else { return }
        let outside = draggingControls || !CGRect(origin: bounds.origin, size: bounds.size).contains(location) || overControls(location)
        let point = normalized(location, in: bounds)
        let time = clock.now()
        lock.lock()
        let kind: CursorKind = outside ? .arrow : Self.currentKind()
        if let last = samples.last, time - last.time < 1.0 / 120.0, last.position.distance(to: point) < 0.0004, last.kind == kind, last.leftDown == leftDown, last.rightDown == rightDown, (last.outsideCapture == true) == outside {
            lock.unlock()
            return
        }
        samples.append(CursorSample(time: time, position: point, leftDown: leftDown, rightDown: rightDown, kind: kind, outsideCapture: outside ? true : nil))
        lock.unlock()
    }

    /// Reads the system pointer that was showing, when AppKit can name it.
    private static func currentKind() -> CursorKind {
        guard let cursor = NSCursor.currentSystem else { return .arrow }
        if matches(cursor, NSCursor.iBeam) || matches(cursor, NSCursor.iBeamCursorForVerticalLayout) {
            return .ibeam
        }
        if matches(cursor, NSCursor.pointingHand) { return .pointingHand }
        if matches(cursor, NSCursor.crosshair) { return .crosshair }
        if matches(cursor, NSCursor.openHand) { return .openHand }
        if matches(cursor, NSCursor.closedHand) { return .closedHand }
        return .arrow
    }

    private static func matches(_ cursor: NSCursor, _ known: NSCursor) -> Bool {
        if cursor === known { return true }
        return cursor.hotSpot == known.hotSpot && cursor.image.size == known.image.size
    }

    private func recordClick(button: PointerButton, isDown: Bool, event: CGEvent, clock: RecordingClock) {
        if draggingControls || overControls(event.location) {
            leftDown = false
            rightDown = false
            appendPointerSample(event: event, clock: clock)
            return
        }
        appendPointerSample(event: event, clock: clock)
        guard let bounds = geometry?.current,
              CGRect(origin: bounds.origin, size: bounds.size).contains(event.location) else { return }
        let click = ClickEvent(
            time: clock.now(),
            position: normalized(event.location, in: bounds),
            button: button,
            isDown: isDown
        )
        lock.lock()
        clicks.append(click)
        lock.unlock()
    }

    private func recordKey(event: CGEvent, clock: RecordingClock) {
        let flags = event.flags
        let shortcut = flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskAlternate)
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        guard !MainActor.assumeIsolated({ SpeakerNotesPanel.shared.isEditing }) else { return }
        // Pelora's global Record, Pause and Flag shortcuts are recorder controls.
        if flags.contains([.maskCommand, .maskControl, .maskAlternate]), !flags.contains(.maskShift),
           [15, 35, 3].contains(keyCode) { return }
        let label = shortcut ? shortcutLabel(flags: flags, keyCode: keyCode) : nil
        let key = KeyEvent(
            time: clock.now(),
            label: label,
            isShortcut: shortcut,
            isTyping: !shortcut
        )
        lock.lock()
        keys.append(key)
        lock.unlock()
    }

    private func normalized(_ location: CGPoint, in geometry: CaptureGeometry) -> Vec2 {
        return CaptureMapping.normalizedPointer(
            location: Vec2(x: location.x, y: location.y),
            captureOrigin: Vec2(x: geometry.origin.x, y: geometry.origin.y),
            captureSize: Size2(width: geometry.size.width, height: geometry.size.height)
        )
    }

    private func shortcutLabel(flags: CGEventFlags, keyCode: Int64) -> String {
        var parts: [String] = []
        if flags.contains(.maskControl) { parts.append("⌃") }
        if flags.contains(.maskAlternate) { parts.append("⌥") }
        if flags.contains(.maskShift) { parts.append("⇧") }
        if flags.contains(.maskCommand) { parts.append("⌘") }
        parts.append(Self.keyName(keyCode))
        return parts.joined()
    }

    private static func keyName(_ keyCode: Int64) -> String {
        let names: [Int64: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
            11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 31: "O", 32: "U",
            34: "I", 35: "P", 37: "L", 38: "J", 40: "K", 45: "N", 46: "M",
            36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋"
        ]
        return names[keyCode] ?? "Key"
    }
}
