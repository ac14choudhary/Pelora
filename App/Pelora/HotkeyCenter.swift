import AppKit
import Carbon

/// Global shortcuts that keep working while another app is frontmost.
/// Carbon hot keys do not need Accessibility; the pointer track still does.
@MainActor
final class HotkeyCenter {
    private var recordHotKey: EventHotKeyRef?
    private var pauseHotKey: EventHotKeyRef?
    private var flagHotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var onToggleRecord: (() -> Void)?
    var onPause: (() -> Void)?
    var onFlag: (() -> Void)?

    func start() {
        stop()
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let event, let userData else { return noErr }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr else { return status }
                guard hotKeyID.signature == 0x50454C52, (1...3).contains(hotKeyID.id) else {
                    return OSStatus(eventNotHandledErr)
                }
                let center = Unmanaged<HotkeyCenter>.fromOpaque(userData).takeUnretainedValue()
                let identifier = hotKeyID.id
                Task { @MainActor in
                    center.handle(identifier)
                }
                return noErr
            },
            1,
            &eventType,
            pointer,
            &handler
        )

        let modifiers = UInt32(controlKey | optionKey | cmdKey)
        let signature = OSType(0x50454C52) // PELR
        let recordID = EventHotKeyID(signature: signature, id: 1)
        let pauseID = EventHotKeyID(signature: signature, id: 2)
        let flagID = EventHotKeyID(signature: signature, id: 3)
        RegisterEventHotKey(UInt32(kVK_ANSI_R), modifiers, recordID, GetApplicationEventTarget(), 0, &recordHotKey)
        RegisterEventHotKey(UInt32(kVK_ANSI_P), modifiers, pauseID, GetApplicationEventTarget(), 0, &pauseHotKey)
        RegisterEventHotKey(UInt32(kVK_ANSI_F), modifiers, flagID, GetApplicationEventTarget(), 0, &flagHotKey)
    }

    func stop() {
        if let recordHotKey {
            UnregisterEventHotKey(recordHotKey)
        }
        if let pauseHotKey {
            UnregisterEventHotKey(pauseHotKey)
        }
        if let flagHotKey {
            UnregisterEventHotKey(flagHotKey)
        }
        if let handler {
            RemoveEventHandler(handler)
        }
        recordHotKey = nil
        pauseHotKey = nil
        flagHotKey = nil
        handler = nil
    }

    private func handle(_ identifier: UInt32) {
        if identifier == 1 {
            onToggleRecord?()
        } else if identifier == 2 {
            onPause?()
        } else if identifier == 3 {
            onFlag?()
        }
    }
}
