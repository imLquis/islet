import SwiftUI

/// The bar on one screen: its windows, and where its widgets are.
@MainActor final class Bar {
    let screen: NSScreen
    let layout: LayoutKind
    let side: Side // Frame only; the others are along the top
    var anchors: [PanelKind: CGRect] = [:] // in the bar window, from its top left
    private(set) var windows: [NSWindow] = []
    private var main: NSWindow? // the one with the widgets

    init(screen: NSScreen, layout: LayoutKind) {
        self.screen = screen
        self.layout = layout
        side = layout == .frame ? Settings.shared.side(of: screen) : .top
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
            let r = Style.radius, inset = Self.insets(side, on: screen)
            let left = inset.left + r, right = inset.right + r, top = inset.top + r, bottom = inset.bottom + r
            for piece in [
                CGRect(x: 0, y: 0, width: left, height: f.height),
                CGRect(x: left, y: 0, width: f.width - left - right, height: top),
                CGRect(x: left, y: f.height - bottom, width: f.width - left - right, height: bottom),
                CGRect(x: f.width - right, y: 0, width: right, height: f.height),
            ] {
                let window = add(NSRect(x: f.minX + piece.minX, y: f.maxY - piece.maxY, width: piece.width, height: piece.height),
                                 FramePiece(piece: piece, screen: f.size, inset: inset))
                window.ignoresMouseEvents = true
            }
            let place = switch side {
            case .left: NSRect(x: f.minX, y: f.minY, width: inset.left, height: f.height)
            case .right: NSRect(x: f.maxX - inset.right, y: f.minY, width: inset.right, height: f.height)
            case .top: NSRect(x: f.minX, y: f.maxY - inset.top, width: f.width, height: inset.top)
            case .bottom: NSRect(x: f.minX, y: f.minY, width: f.width, height: inset.bottom)
            }
            main = add(place, FrameBar(bar: self))
            for (edge, kind, length) in EdgeStrip.panels where edge != side {
                let strip = add(EdgeStrip.frame(edge, length, on: f), EdgeStrip(kind: kind, edge: edge, bar: self))
                strip.level = .statusBar // above the windows
                strip.ignoresMouseEvents = false // else an invisible window gets none
            }
        }
    }

    /// Frame: how thick it is on each edge. Along the top it is at least as high as the notch.
    static func insets(_ side: Side, on screen: NSScreen?) -> NSEdgeInsets {
        var inset = NSEdgeInsets(top: Style.border, left: Style.border, bottom: Style.border, right: Style.border)
        switch side {
        case .left: inset.left = Style.barWidth
        case .right: inset.right = Style.barWidth
        case .top: inset.top = max(Style.topBar, screen?.safeAreaInsets.top ?? 0)
        case .bottom: inset.bottom = Style.topBar
        }
        return inset
    }

    /// Frame: the opening for the windows, on the screen
    static func opening(_ side: Side, on screen: NSScreen) -> NSRect {
        let f = screen.frame, inset = insets(side, on: screen)
        return NSRect(x: f.minX + inset.left, y: f.minY + inset.bottom,
                      width: f.width - inset.left - inset.right, height: f.height - inset.top - inset.bottom)
    }

    /// Where a panel can be, on the screen
    func space(below kind: PanelKind) -> NSRect {
        if layout == .frame { return Self.opening(side, on: screen) }
        let f = screen.frame
        let top = switch layout {
        case .capsule: f.maxY - Style.border - Style.topBar - 8
        case .islands: (anchor(kind)?.minY ?? f.maxY - 40) - 8
        default: f.maxY - Style.topBar
        }
        return NSRect(x: f.minX, y: f.minY, width: f.width, height: top - f.minY)
    }

    static func applyGaps() {
        let settings = Settings.shared, layout = settings.config.layout
        let all = gaps(layout, settings.config.position)
        var own: [Gaps.Override] = []
        if layout == .frame {
            let screens = NSScreen.screens
            own = screens.map { .init(uuid: $0.uuid, name: $0.localizedName, gaps: gaps(layout, settings.side(of: $0), on: $0)) }
            let connected = Set(screens.map(\.uuid)) // the others keep theirs for when they are back
            own += settings.monitors.filter { !connected.contains($0.key) }.sorted { $0.key < $1.key }
                .map { .init(uuid: $0.key, name: $0.value.name, gaps: gaps(layout, $0.value.side)) }
        }
        all.apply(overrides: own.filter { $0.gaps != all && !$0.uuid.isEmpty })
    }

    static func gaps(_ layout: LayoutKind, _ side: Side = .top, on screen: NSScreen? = nil) -> Gaps {
        let gap = Int(Style.gap)
        switch layout {
        case .islands: return Gaps(top: 48, bottom: gap, left: gap, right: gap)
        case .full: return Gaps(top: Int(Style.topBar) + gap, bottom: gap, left: gap, right: gap)
        case .capsule: return Gaps(top: Int(Style.border + Style.topBar) + 12, bottom: gap, left: gap, right: gap)
        case .frame:
            let inset = insets(side, on: screen)
            return Gaps(top: Int(inset.top) + 10, bottom: Int(inset.bottom) + 10, left: Int(inset.left) + 10, right: Int(inset.right) + 10)
        }
    }

    /// The widget's place on the screen
    func anchor(_ kind: PanelKind) -> NSRect? {
        guard let main else { return nil }
        return anchors[kind].map { NSRect(x: main.frame.minX + $0.minX, y: main.frame.maxY - $0.maxY, width: $0.width, height: $0.height) }
    }

    /// The app in front fills the whole screen: a game, a film
    var covered: Bool {
        guard let app = NSWorkspace.shared.frontmostApplication?.processIdentifier, let main = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        let f = screen.frame, whole = CGRect(x: f.minX, y: main.frame.maxY - f.maxY, width: f.width, height: f.height)
        return list.contains { window in
            guard window[kCGWindowOwnerPID as String] as? pid_t == app, let box = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: box) else { return false }
            return frame.contains(whole)
        }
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
