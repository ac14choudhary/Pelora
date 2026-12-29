import AppKit
import Carbon

@MainActor
final class HotkeyCenter {
    private var monitor: Any?
    private var localMonitor: Any?
    var onToggleRecord: (() -> Void)?
    var onPause: (() -> Void)?

    func start() {
        stop()
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let keyCode = event.keyCode
            let flags = event.modifierFlags
            Task { @MainActor in
                self?.handle(keyCode: keyCode, flags: flags)
            }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handle(keyCode: event.keyCode, flags: event.modifierFlags)
            return event
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
        monitor = nil
        localMonitor = nil
    }

    private func handle(keyCode: UInt16, flags: NSEvent.ModifierFlags) {
        let flags = flags.intersection(.deviceIndependentFlagsMask)
        let chord: NSEvent.ModifierFlags = [.command, .option, .control]
        guard flags.contains(chord) else { return }
        if keyCode == 15 { // R
            onToggleRecord?()
        } else if keyCode == 35 { // P
            onPause?()
        }
    }
}
