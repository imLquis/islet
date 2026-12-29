import AppKit

/// Volume and brightness keys. With Accessibility access islet handles them itself, so that
/// only its own display shows up. Without it macOS does, and shows its display as well.
/// Only sees these special keys, not what is typed.
@MainActor final class MediaKeys {
    static let shared = MediaKeys()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    func start() {
        // Sent when the list of allowed apps changes, slightly before it takes effect
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main) { _ in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(500))
                MediaKeys.shared.update()
            }
        }
        update()
    }

    private func update() {
        let allowed = AXIsProcessTrusted()
        if !allowed, let tap {
            CFMachPortInvalidate(tap)
            if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
            self.tap = nil
        } else if allowed, tap == nil {
            tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                    eventsOfInterest: 1 << NSEvent.EventType.systemDefined.rawValue, callback: { _, type, event, _ in
                MainActor.assumeIsolated { MediaKeys.shared.received(type, event) } ? nil : Unmanaged.passUnretained(event)
            }, userInfo: nil)
            guard let tap else { return }
            source = CFMachPortCreateRunLoopSource(nil, tap, 0)
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
    }

    /// True if the event was used up here
    private func received(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard let key = NSEvent(cgEvent: event), key.type == .systemDefined, key.subtype.rawValue == 8 else { return false }
        return handle(key: key.data1 >> 16 & 0xFFFF, down: key.data1 >> 8 & 0xFF == 0xA, fine: key.modifierFlags.isSuperset(of: [.shift, .option]))
    }

    /// Codes from IOKit's ev_keymap.h. Shift+Option makes smaller steps, as in macOS.
    func handle(key: Int, down: Bool, fine: Bool) -> Bool {
        let step = fine ? 1.0 / 64 : 1.0 / 16, audio = Audio.output, brightness = Brightness.shared
        switch key {
        case 0, 1: // volume up, down
            guard let volume = audio.volume else { return false }
            if down { audio.set(volume: volume + (key == 0 ? step : -step)); HUD.shared.show(.volume) }
        case 7: // mute
            guard audio.canMute else { return false }
            if down { audio.toggleMute(); HUD.shared.show(.volume) }
        case 2, 3: // brightness up, down
            guard let level = brightness.level else { return false }
            if down { brightness.set(level + (key == 2 ? step : -step)); HUD.shared.show(.brightness) }
        default: return false
        }
        return true
    }
}
