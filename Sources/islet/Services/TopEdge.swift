import AppKit

/// Keeps the hidden menu bar from showing: with keepMenuBarHidden in config.json it is made
/// fully transparent, and then it also lets the mouse through, so the pointer at the top edge
/// brings nothing in. A private call of macOS's window server, the one yabai uses for its
/// menubar_opacity; where it is missing, nothing changes.
///
/// The menu bar still notices the pointer on the top edge of a screen: with separate Spaces per
/// monitor it makes that screen active, and the app in front there takes the focus. That is
/// handed straight back, unless a click or a key brought the new app. A window manager that moves
/// the pointer to the focused window (OmniWM can) would then take it away: it is put back.
@MainActor enum TopEdge {
    private typealias Connection = @convention(c) () -> Int32
    private typealias SetAlpha = @convention(c) (Int32, Double, Double, Float) -> Int32
    private static let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static let connection = library.flatMap { dlsym($0, "SLSMainConnectionID") }.map { unsafeBitCast($0, to: Connection.self) }
    private static let setAlpha = library.flatMap { dlsym($0, "SLSSetMenuBarInsetAndAlpha") }.map { unsafeBitCast($0, to: SetAlpha.self) }
    private static var clear = false
    private static var front: NSRunningApplication? // set when watching starts: a static is only made when first read
    private static var lastInput = Date.distantPast // a click or a key
    private static var handingBack: NSRunningApplication?
    private static var watching = false

    /// After a change to the settings or the screens, and on waking: set it again, in case
    /// macOS put the menu bar back
    static func update() { set(clear: Settings.shared.config.keepMenuBarHidden) }

    /// On quitting: the menu bar as macOS keeps it
    static func restore() { if clear { set(clear: false) } }

    private static func set(clear: Bool) {
        guard let connection, let setAlpha, clear || self.clear else { return }
        _ = setAlpha(connection(), 0, 1, clear ? 0 : 1)
        self.clear = clear
        if clear, !watching { watch() }
    }

    private static func watch() {
        watching = true
        front = NSWorkspace.shared.frontmostApplication
        // Key presses only reach this with Accessibility; without it, only the clicks
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]) { _ in
            MainActor.assumeIsolated { lastInput = Date() }
        }
        NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { event in
            lastInput = Date()
            return event
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { activated(app) }
        }
    }

    private static func activated(_ app: NSRunningApplication?) {
        let previous = front
        front = app
        if let back = handingBack, back == app { handingBack = nil; return } // the one handed back
        guard clear, let app, let previous, previous != app, !previous.isTerminated,
              Date().timeIntervalSince(lastInput) > 0.5, NSEvent.pressedMouseButtons == 0,
              let place = CGEvent(source: nil)?.location, pointerOnTopEdge() else { return }
        handingBack = previous
        previous.activate()
        keep(CGPoint(x: place.x, y: place.y + 2)) // off the edge, or the menu bar takes the focus again
    }

    /// For a moment: if the pointer jumps away (the window manager moving it, faster than a hand
    /// could), it goes back. Where the hand moves it meanwhile counts.
    private static func keep(_ place: CGPoint) {
        var last = place
        CGWarpMouseCursorPosition(place)
        CGAssociateMouseAndMouseCursorPosition(1) // else the pointer stops for a moment after the warp
        let until = Date().addingTimeInterval(1)
        Timer.scheduledTimer(withTimeInterval: 1.0 / 120, repeats: true) { timer in
            MainActor.assumeIsolated {
                guard Date() < until, let now = CGEvent(source: nil)?.location else { timer.invalidate(); return }
                if hypot(now.x - last.x, now.y - last.y) > 150 {
                    CGWarpMouseCursorPosition(last)
                    CGAssociateMouseAndMouseCursorPosition(1)
                } else {
                    last = now
                }
            }
        }
    }

    /// On the top row of a screen with no screen above it, where the menu bar notices it
    private static func pointerOnTopEdge() -> Bool {
        guard let p = CGEvent(source: nil)?.location else { return false }
        let screens = NSScreen.screens.compactMap { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }
            .map(CGDisplayBounds)
        guard let screen = screens.first(where: { $0.minX <= p.x && p.x < $0.maxX && $0.minY <= p.y && p.y < $0.minY + 1 }) else { return false }
        return !screens.contains { $0.contains(CGPoint(x: p.x, y: screen.minY - 1)) }
    }
}
