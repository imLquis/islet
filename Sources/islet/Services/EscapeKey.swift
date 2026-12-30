import Carbon.HIToolbox

/// Esc closes the open panel and the moment, wherever the keyboard is. It is taken from the
/// other apps only while one is open: a hot key, which needs no permission, held just then.
@MainActor enum EscapeKey {
    private static var key: EventHotKeyRef?
    private static var handler: EventHandlerRef?

    static func update() {
        let wanted = Panels.shared.open != nil || Panels.moments.open != nil
        if wanted, key == nil {
            if handler == nil {
                var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
                InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                    MainActor.assumeIsolated { Panels.shared.close(); Moments.shared.end() }
                    return noErr
                }, 1, &type, nil, &handler)
            }
            RegisterEventHotKey(UInt32(kVK_Escape), 0, EventHotKeyID(signature: OSType(0x6973_6C74), id: 1), GetApplicationEventTarget(), 0, &key)
        } else if !wanted, let held = key {
            UnregisterEventHotKey(held)
            key = nil
        }
    }
}
