import Carbon.HIToolbox
import Foundation

/// System-wide shortcuts through Carbon, which needs no extra permission.
@MainActor
enum Hotkeys {
    private static var refs: [UInt32: EventHotKeyRef] = [:]
    private static var actions: [UInt32: () -> Void] = [:]
    private static var installed = false

    static func set(id: UInt32, keyCode: Int, modifiers: UInt32?, action: @escaping () -> Void) {
        if let ref = refs.removeValue(forKey: id) { UnregisterEventHotKey(ref) }
        actions[id] = action
        guard let modifiers else { return }
        install()
        var ref: EventHotKeyRef?
        let identifier = EventHotKeyID(signature: OSType(0x464C5744), id: id)
        if RegisterEventHotKey(UInt32(keyCode), modifiers, identifier, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
            refs[id] = ref
        }
    }

    private static func install() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var identifier = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            let id = identifier.id
            DispatchQueue.main.async { MainActor.assumeIsolated { Hotkeys.actions[id]?() } }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
