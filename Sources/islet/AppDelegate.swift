import SwiftUI

let channel = Notification.Name("islet.command")

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private var bars: [Bar] = []
    private var island = false // whether the bars have one

    func applicationDidFinishLaunching(_: Notification) {
        Settings.shared.start(); Theme.shared.start(); Clock.shared.start()
        Audio.output.start(); Audio.input.start(); WindowManager.shared.start(); Panels.shared.start(); Previews.shared.start()
        Battery.shared.start(); Agenda.shared.start(); Music.shared.start()
        Brightness.shared.start(); Switches.shared.start(); MediaKeys.shared.start(); Notices.shared.start()
        Settings.shared.changed = { [weak self] in self?.rebuild() }
        Moments.shared.bars = { [weak self] in self?.bars ?? [] }
        // An app may come to fill the screen, or stop: the bars go below it, or back above
        WindowManager.shared.updated = { [weak self] in self?.bars.forEach { $0.restack() } }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600)) // until its window is in place
                self?.bars.forEach { $0.restack() }
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { TopEdge.update() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuild(force: true) }
        }
        DistributedNotificationCenter.default().addObserver(forName: channel, object: nil, queue: .main) { [weak self] note in
            let words = (note.object as? String ?? "").components(separatedBy: "\n")
            MainActor.assumeIsolated { self?.run(words) }
        }
        rebuild()
    }

    func applicationWillTerminate(_: Notification) {
        WindowManager.shared.stop()
        TopEdge.restore()
        // Leave gaps that also suit the menu bar
        if Settings.shared.config.manageGaps { Bar.gaps(.islands).apply() }
    }

    private func rebuild(force: Bool = false) {
        let layout = Settings.shared.config.layout
        let sides = NSScreen.screens.map { Settings.shared.side(of: $0) }
        if Settings.shared.config.manageGaps { Bar.applyGaps() } // may differ though no bar moves
        TopEdge.update()
        guard force || bars.first?.layout != layout || bars.map(\.side) != sides || island != Settings.shared.config.island else { return }
        island = Settings.shared.config.island
        let open = Panels.shared.open, screen = Panels.shared.bar?.screen
        Panels.shared.close(animated: false)
        let old = bars
        bars = NSScreen.screens.map { Bar(screen: $0, layout: layout) } // new ones first: no flash
        old.forEach { $0.remove() }
        if !old.isEmpty { Theme.shared.load() }
        // The control center switches layouts: open it again in the new one, once that is laid out
        if let open, let bar = bars.first(where: { $0.screen == screen }) {
            Task {
                try? await Task.sleep(for: .milliseconds(100))
                if Panels.shared.open == nil { Panels.shared.toggle(open, on: bar) }
            }
        }
    }

    private func run(_ words: [String]) {
        switch words[0] {
        case "layout":
            let all = LayoutKind.allCases, now = all.firstIndex(of: Settings.shared.config.layout)!
            Settings.shared.set(layout: LayoutKind(rawValue: words[1]) ?? all[(now + 1) % all.count])
        case "position": // of the monitor with the mouse
            let mouse = NSEvent.mouseLocation, here = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.screens.first
            if let side = Side(rawValue: words[1]) { Settings.shared.set(side: side, on: words.last == "all" ? nil : here) }
        case "toggle":
            if let kind = PanelKind(rawValue: words[1]), let bar = bars.first { Panels.shared.toggle(kind, on: bar) }
        case "timer": if let minutes = Int(words[1]) { Countdown.shared.start(minutes: minutes) } else { Countdown.shared.cancel() }
        case "snapshot": snapshot(words[1])
        case "quit": NSApp.terminate(nil)
        default: break
        }
    }

    /// The shell's own windows on a plain background, as they lie on the main screen
    private func snapshot(_ path: String) {
        guard let bar = bars.first else { return }
        let screen = bar.screen.frame
        let image = NSImage(size: screen.size)
        image.lockFocus()
        NSColor(white: 0.45, alpha: 1).setFill()
        NSRect(origin: .zero, size: screen.size).fill()
        for window in bar.windows + [Panels.shared.window, Panels.moments.window, HUD.shared.window].compactMap({ $0 }) {
            guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: rep)
            rep.draw(in: window.frame.offsetBy(dx: -screen.minX, dy: -screen.minY), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
        }
        image.unlockFocus()
        if let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
    }
}
