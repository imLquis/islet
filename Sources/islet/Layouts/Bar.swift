import SwiftUI

/// The bar on one screen: its windows, and where its widgets are.
@MainActor final class Bar {
    let screen: NSScreen
    let layout: LayoutKind
    var anchors: [PanelKind: CGRect] = [:] // in the bar window, from its top left
    private(set) var windows: [NSWindow] = []
    private var main: NSWindow? // the one with the widgets

    init(screen: NSScreen, layout: LayoutKind) {
        self.screen = screen
        self.layout = layout
        let f = screen.frame
        switch layout {
        case .islands:
            main = add(NSRect(x: f.minX, y: f.maxY - 40, width: f.width, height: 40), IslandsBar(bar: self))
        case .full, .capsule:
            let height = Style.topBar + (layout == .capsule ? Style.border : 0)
            main = add(NSRect(x: f.minX, y: f.maxY - height, width: f.width, height: height), TopBar(bar: self))
        case .frame:
            // The border is made of four windows, not one as big as the screen: less memory,
            // and nothing in the way of clicks. Together they show one drawing.
            let r = Style.radius, left = Style.barWidth + r, edge = Style.border + r
            for piece in [
                CGRect(x: 0, y: 0, width: left, height: f.height),
                CGRect(x: left, y: 0, width: f.width - left - edge, height: edge),
                CGRect(x: left, y: f.height - edge, width: f.width - left - edge, height: edge),
                CGRect(x: f.width - edge, y: 0, width: edge, height: f.height),
            ] {
                let window = add(NSRect(x: f.minX + piece.minX, y: f.maxY - piece.maxY, width: piece.width, height: piece.height),
                                 FramePiece(piece: piece, screen: f.size))
                window.ignoresMouseEvents = true
            }
            main = add(NSRect(x: f.minX, y: f.minY, width: Style.barWidth, height: f.height), FrameBar(bar: self))
        }
    }

    static func gaps(_ layout: LayoutKind) -> Gaps {
        let gap = Int(Style.gap)
        switch layout {
        case .islands: return Gaps(top: 48, bottom: gap, left: gap, right: gap)
        case .full: return Gaps(top: Int(Style.topBar) + gap, bottom: gap, left: gap, right: gap)
        case .capsule: return Gaps(top: Int(Style.border + Style.topBar) + 12, bottom: gap, left: gap, right: gap)
        case .frame:
            let edge = Int(Style.border) + 10
            return Gaps(top: edge, bottom: edge, left: Int(Style.barWidth) + 10, right: edge)
        }
    }

    /// The widget's place on the screen
    func anchor(_ kind: PanelKind) -> NSRect? {
        guard let main else { return nil }
        return anchors[kind].map { NSRect(x: main.frame.minX + $0.minX, y: main.frame.maxY - $0.maxY, width: $0.width, height: $0.height) }
    }

    func remove() {
        windows.forEach { $0.orderOut(nil) }
        windows = []
        main = nil // its views hold this bar, so neither would ever go
    }

    private func add(_ frame: NSRect, _ view: some View) -> NSWindow {
        let window = ShellWindow(frame: frame, view: view)
        window.level = NSWindow.Level(-20) // above the desktop, below windows
        window.orderFrontRegardless()
        windows.append(window)
        return window
    }
}

/// A borderless window that never takes the focus and reacts to the first click
final class ShellWindow: NSPanel {
    init(frame: NSRect, view: some View) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let host = Host(rootView: AnyView(view.focusEffectDisabled()))
        host.sizingOptions = []
        host.safeAreaRegions = []
        contentView = host
        setFrame(frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    // Nothing here is used with the keyboard. With "Keyboard navigation" on in macOS, a clicked
    // button would become the focused one and keep a ring around it.
    override func makeFirstResponder(_ responder: NSResponder?) -> Bool { responder == nil && super.makeFirstResponder(nil) }
    override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }

    private final class Host: NSHostingView<AnyView> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
}
