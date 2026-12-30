import SwiftUI

/// The bar on one screen: its windows, and where its widgets are.
@MainActor final class Bar {
    let screen: NSScreen
    let layout: LayoutKind
    let side: Side // that the bar is on
    var anchors: [PanelKind: CGRect] = [:] // in the bar window, from its top left
    var spaces: [String: CGRect] = [:] // the workspaces, the same way
    private(set) var windows: [NSWindow] = []
    private var main: NSWindow? // the one with the widgets

    init(screen: NSScreen, layout: LayoutKind) {
        self.screen = screen
        self.layout = layout
        side = Settings.shared.side(of: screen)
        let f = screen.frame
        switch layout {
        case .islands:
            main = add(Self.strip(side, Self.depth(layout, side) + 4, on: f), IslandsBar(bar: self))
        case .full, .capsule:
            // The capsule's window is a little thicker, for its outline
            let thick = Self.depth(layout, side) + (layout == .capsule ? 4 : 0)
            main = add(Self.strip(side, thick, on: f), FullBar(bar: self))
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
            main = add(Self.strip(side, Self.depth(layout, side, on: screen), on: f), FrameBar(bar: self))
        }
        for (edge, kind, length) in EdgeStrip.panels where edge != side {
            let strip = add(EdgeStrip.frame(edge, length, on: f), EdgeStrip(kind: kind, edge: edge, bar: self))
            strip.level = .statusBar // above the windows
            strip.ignoresMouseEvents = false // else an invisible window gets none
        }
        if Settings.shared.config.island { addIsland() }
        restack()
    }

    /// Above the windows, so that nothing macOS draws for them (their shadows, the hidden menu
    /// bar) tints it, and it has the same colour as its panels. Below them while an app fills
    /// the whole screen, such as a game or a film.
    func restack() {
        let level: NSWindow.Level = covered ? NSWindow.Level(-20) : .floating
        for window in windows where window.level != .statusBar && window.level != level { window.level = level }
    }

    /// At the top middle: at the notch, if the screen has one and the bar is not along the top;
    /// else out of the border or bar there, or floating, below the bar if it is there
    private func addIsland() {
        let f = screen.frame, size = IslandStage.size
        var attach = IslandStage.Attach.none, top: CGFloat = side == .top ? Self.depth(layout, side, on: screen) + 6 : 6
        if side != .top, screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            attach = .notch(CGSize(width: right.minX - left.maxX, height: screen.safeAreaInsets.top))
            top = 0
        } else if layout == .frame || layout == .full && side == .top {
            attach = .border
            top = layout == .frame ? Self.insets(side, on: screen).top : Self.depth(layout, side, on: screen)
        }
        let frame = NSRect(x: (f.midX - size.width / 2).rounded(), y: f.maxY - size.height, width: size.width, height: size.height)
        let window = add(frame, IslandStage(screen: screen.uuid, attach: attach, top: top, edge: side != .top, frame: frame))
        window.level = .statusBar // over the menu bar, where the notch is
        window.identifier = NSUserInterfaceItemIdentifier("island")
    }

    /// A band along one edge of the screen
    static func strip(_ side: Side, _ thick: CGFloat, on f: NSRect) -> NSRect {
        switch side {
        case .left: NSRect(x: f.minX, y: f.minY, width: thick, height: f.height)
        case .right: NSRect(x: f.maxX - thick, y: f.minY, width: thick, height: f.height)
        case .top: NSRect(x: f.minX, y: f.maxY - thick, width: f.width, height: thick)
        case .bottom: NSRect(x: f.minX, y: f.minY, width: f.width, height: thick)
        }
    }

    /// Full, Capsule and Frame: how thick the bar is
    static func thickness(_ side: Side) -> CGFloat { side.vertical ? Style.barWidth : Style.topBar }

    /// How far the bar reaches into the screen from its edge: panels slide out there
    static func depth(_ layout: LayoutKind, _ side: Side, on screen: NSScreen? = nil) -> CGFloat {
        switch layout {
        case .islands: Style.border + Style.islandHeight
        case .full: thickness(side)
        case .capsule: Style.border + thickness(side)
        case .frame:
            switch (insets(side, on: screen), side) {
            case let (inset, .left): inset.left
            case let (inset, .right): inset.right
            case let (inset, .top): inset.top
            case let (inset, .bottom): inset.bottom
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

    /// Where a panel can be, on the screen: all of it but the bar
    static func space(_ layout: LayoutKind, _ side: Side, on screen: NSScreen) -> NSRect {
        if layout == .frame { return opening(side, on: screen) }
        let depth = depth(layout, side, on: screen)
        var space = screen.frame
        switch side {
        case .left: space.origin.x += depth; space.size.width -= depth
        case .right: space.size.width -= depth
        case .top: space.size.height -= depth
        case .bottom: space.origin.y += depth; space.size.height -= depth
        }
        return space
    }

    var space: NSRect { Self.space(layout, side, on: screen) }

    static func applyGaps() {
        let settings = Settings.shared, layout = settings.config.layout
        let all = gaps(layout, settings.config.position)
        let screens = NSScreen.screens
        var own = screens.map { Gaps.Override(uuid: $0.uuid, name: $0.localizedName, gaps: gaps(layout, settings.side(of: $0), on: $0)) }
        let connected = Set(screens.map(\.uuid)) // the others keep theirs for when they are back
        own += settings.monitors.filter { !connected.contains($0.key) }.sorted { $0.key < $1.key }
            .map { .init(uuid: $0.key, name: $0.value.name, gaps: gaps(layout, $0.value.side)) }
        all.apply(overrides: own.filter { $0.gaps != all && !$0.uuid.isEmpty })
    }

    static func gaps(_ layout: LayoutKind, _ side: Side = .top, on screen: NSScreen? = nil) -> Gaps {
        let gap = Int(Style.gap)
        if layout == .frame {
            let inset = insets(side, on: screen)
            return Gaps(top: Int(inset.top) + 10, bottom: Int(inset.bottom) + 10, left: Int(inset.left) + 10, right: Int(inset.right) + 10)
        }
        // Between the bar and the windows
        let near = Int(depth(layout, side, on: screen)) + (layout == .full ? gap : 12)
        var gaps = Gaps(top: gap, bottom: gap, left: gap, right: gap)
        switch side {
        case .left: gaps.left = near
        case .right: gaps.right = near
        case .top: gaps.top = near
        case .bottom: gaps.bottom = near
        }
        return gaps
    }

    /// The widget's place on the screen
    func anchor(_ kind: PanelKind) -> NSRect? {
        guard let main else { return nil }
        let box = kind == .workspace ? Panels.shared.space.flatMap { spaces[$0] } : anchors[kind]
        return box.map { NSRect(x: main.frame.minX + $0.minX, y: main.frame.maxY - $0.maxY, width: $0.width, height: $0.height) }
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
