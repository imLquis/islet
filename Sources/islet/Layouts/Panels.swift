import SwiftUI

/// Opens one panel at a time, where the mouse is: at the widget under it, or at the edge
/// of the screen that was pushed. From one widget to the next the same panel glides along the bar.
/// If the mouse opened it, it closes when the mouse leaves. A click on its widget or anywhere on
/// it keeps it open. Both close on a click elsewhere or when another window or workspace comes to
/// the front.
@MainActor @Observable final class Panels {
    static let shared = Panels()
    /// Moments have their own, so that they show while a panel is open too
    static let moments = Panels()
    private(set) var open: PanelKind?
    private(set) var space: String? // the workspace whose panel is open
    private(set) var kept = false // open until a click closes it
    @ObservationIgnored private var changed = Date.distantPast // when it opened, moved or was kept
    @ObservationIgnored private(set) weak var bar: Bar?
    /// As big as the space next to the bar, so that the panel can move in it. Where it is empty,
    /// clicks go to the windows below.
    @ObservationIgnored private(set) var window: ShellWindow?
    private(set) var state = PanelState() // islands and the capsule open where it joins them
    @ObservationIgnored private var clicks: Any?
    @ObservationIgnored private var ownClicks: Any?
    @ObservationIgnored private var waiting: Task<Void, Never>? // until the mouse has rested on a widget
    @ObservationIgnored private var leaving: Task<Void, Never>? // if the panel closes when the mouse leaves
    @ObservationIgnored private var settling: Task<Void, Never>? // until the panel is where it goes

    func start() {
        // Only sees clicks in other apps, which are the ones that should close it
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in
            MainActor.assumeIsolated { Panels.shared.close() }
        }
        // And this one those in islet: any click on the panel keeps it
        ownClicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            MainActor.assumeIsolated {
                let panels = Panels.shared
                if let window = panels.window, event.window === window, !panels.kept { panels.keep() }
            }
            return event
        }
        WindowManager.shared.focusChanged = { Panels.shared.close() }
    }

    /// A click on a widget. The first one keeps its panel open, the next one closes it; but not
    /// right after something changed, as that is a double click or was meant for what was there.
    func toggle(_ kind: PanelKind, on bar: Bar) {
        waiting?.cancel()
        // The hub's button closes the hub on any page; asked for by name, a page opens
        if open.map({ kind == .dashboard ? !$0.inHub : $0 != kind }) ?? true || self.bar !== bar {
            show(kind, on: bar, space: kind == .workspace ? WindowManager.shared.focused : nil)
            keep()
        } else if !kept {
            keep()
        } else if Date().timeIntervalSince(changed) > 0.5 {
            close()
        }
    }

    /// The mouse came to a widget, or left it. Resting there for a moment opens its panel; just
    /// passing over it does not, and nothing does while a panel is kept open.
    func hover(_ kind: PanelKind, on bar: Bar, _ inside: Bool, space: String? = nil) {
        waiting?.cancel()
        guard inside, !kept, kind.available, open?.place != kind.place || self.bar !== bar || space != self.space else { return }
        waiting = Task {
            try? await Task.sleep(for: .milliseconds(open == nil ? 150 : 80))
            guard !Task.isCancelled, !kept, NSEvent.pressedMouseButtons & 1 == 0, !bar.covered else { return }
            show(kind, on: bar, space: space)
            closeWhenLeft()
        }
    }

    /// A moment, out of the middle of the bar: on Panels.moments
    func moment(on bar: Bar) { show(.moment, on: bar) }

    /// Another page of the hub, from its tabs
    func page(_ kind: PanelKind) {
        guard let bar, open?.inHub == true, open != kind else { return }
        show(kind, on: bar)
        keep()
    }

    /// Opened by the mouse at the edge of the screen
    func push(_ kind: PanelKind, from edge: Side, on bar: Bar) {
        show(kind, on: bar, pushed: edge)
        closeWhenLeft()
    }

    /// Closes the panel when the mouse goes away from it and from what opened it
    private func closeWhenLeft() {
        guard let window else { return }
        let state = state, start = NSEvent.mouseLocation
        leaving?.cancel()
        leaving = Task { [weak self] in
            var away = 0
            while away < 3 { // 0.3 seconds
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, let self, self.window === window, let open else { return }
                let mouse = NSEvent.mouseLocation, box = state.box
                let panel = NSRect(x: window.frame.minX + box.minX, y: window.frame.maxY - box.maxY, width: box.width, height: box.height)
                let source = (state.pushed ? nil : bar?.anchor(open)) ?? NSRect(origin: start, size: .zero)
                let extras = state.extras.map { NSRect(x: window.frame.minX + $0.minX, y: window.frame.maxY - $0.maxY, width: $0.width, height: $0.height) }
                let near = ([panel, source] + extras).contains { $0.insetBy(dx: -24, dy: -24).contains(mouse) }
                away = near || NSEvent.pressedMouseButtons != 0 ? 0 : away + 1
            }
            self?.close()
        }
    }

    private func keep() {
        guard open != nil else { return }
        leaving?.cancel()
        kept = true
        changed = Date()
    }

    func close(animated: Bool = true) {
        waiting?.cancel()
        leaving?.cancel()
        guard open != nil else { return }
        open = nil
        kept = false
        EscapeKey.update()
        guard let old = window else { return }
        window = nil
        let state = state
        guard animated else { state.joined = false; return old.orderOut(nil) }
        old.ignoresMouseEvents = true
        withAnimation(Style.motion) { state.visible = false } completion: { old.orderOut(nil); state.joined = false }
    }

    private func show(_ kind: PanelKind, on bar: Bar, pushed edge: Side? = nil, space: String? = nil) {
        guard kind.available else { return }
        let before = self.space
        self.space = space // the workspace panel's anchor depends on it
        guard bar.anchor(kind) != nil else { self.space = before; return }
        defer { EscapeKey.update() }
        if open != nil, self.bar === bar, edge == nil, !state.pushed { // from widget to widget
            open = kind
            kept = false
            changed = Date()
            state.settled = false
            return withAnimation(Style.glide) { state.kind = kind; state.space = space }
        }
        close()
        self.space = space
        self.bar = bar
        open = kind
        changed = Date()
        let state = PanelState() // its own, as the panel before may still be closing
        state.kind = kind
        state.space = space
        state.edge = edge ?? bar.side
        state.pushed = edge != nil
        state.bar = bar
        state.joined = true
        switch bar.layout {
        case .frame, .full: state.look = .flat
        case .capsule: state.look = .outlined; state.fill = 0.95
        case .islands: state.look = edge == nil ? .neck : .outlined; state.fill = 0.9
        }
        self.state = state
        let window = ShellWindow(frame: bar.space, view: PanelStage(state: state) { [weak self] kind, size in
            if self?.state === state, state.kind == kind { self?.place(size) }
        })
        window.level = self === Panels.moments ? NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1) : .popUpMenu
        self.window = window
        window.orderFrontRegardless()
    }

    /// The panel's size is known, or has changed
    private func place(_ size: CGSize) {
        guard let window, let bar, let open, let anchor = bar.anchor(open) else { return }
        let space = window.frame, vertical = state.edge.vertical, neck = state.look == .neck
        let length = vertical ? space.height : space.width
        // Along the edge, from the top or left of the space
        let source = vertical ? (space.maxY - anchor.maxY, space.maxY - anchor.minY) : (anchor.minX - space.minX, anchor.maxX - space.minX)
        // Islands: the panel reaches past its island on both sides, for the neck to flow into it
        var long = vertical ? size.height : size.width
        if neck { long = max(long, source.1 - source.0 + 2 * NeckShape.room) }
        let middle = state.pushed ? length / 2 : (source.0 + source.1) / 2
        var start = (middle - long / 2).rounded(), corner: Side.Corner?
        switch bar.layout {
        case .frame:
            // Too close to a corner for its flare: into the corner
            let room = 2 * AttachedShape.flare
            if start < room { start = 0; corner = .start } else if start + long > length - room { start = length - long; corner = .end }
        default:
            let margin: CGFloat = switch bar.layout {
            case .islands: IslandsBar.margin
            case .capsule: Style.gap + Bar.thickness(bar.side) / 2 + AttachedShape.flare // where the capsule is straight
            default: AttachedShape.flare
            }
            start = max(min(start, length - margin - long), margin)
        }
        if neck { // past the island by too little for the neck to flow out: in line with it
            if start < source.0, start > source.0 - NeckShape.room { start = source.0 }
            if start + long > source.1, start + long < source.1 + NeckShape.room { start = source.1 - long }
        }
        let across = vertical ? size.width : size.height
        let deep = switch state.edge { case .left, .top: 0.0; case .right: space.width - across; case .bottom: space.height - across }
        let box = vertical ? CGRect(x: deep, y: start, width: across, height: long) : CGRect(x: start, y: deep, width: long, height: across)
        let screen = bar.screen.frame, offset = vertical ? screen.maxY - space.maxY : space.minX - screen.minX
        let span = offset + start ... offset + start + long
        let ends = PanelState.Ends(start: source.0 - start > 0 ? 1 : 0, end: start + long - source.1 > 0 ? 1 : 0,
                                   before: source.0 - start, after: start + long - source.1)
        state.goal = box
        let state = state
        if !state.settled {
            settling?.cancel()
            settling = Task {
                try? await Task.sleep(for: .milliseconds(250))
                if !Task.isCancelled { state.settled = true }
            }
        }
        func move() { state.box = box; state.corner = corner; state.span = span; state.ends = ends }
        guard !state.visible else { return withAnimation(Style.glide) { move() } }
        move()
        DispatchQueue.main.async { if self.state === state, self.open != nil { withAnimation(Style.motion) { state.visible = true } } }
    }
}

@MainActor @Observable final class PanelState {
    var kind = PanelKind.dashboard
    var space: String? // of the workspace panel
    /// What it is drawn on. Flat: it grows out of the bar or border, the same colour. Outlined:
    /// it grows out of the capsule or the edge, with an outline. Neck: it hangs from its island.
    /// Card: it floats.
    enum Look { case flat, outlined, neck, card }
    /// Islands: how the panel meets its island at each end, as for NeckShape
    struct Ends: Equatable { var start = 0.0, end = 0.0, before = 0.0, after = 0.0 }
    @ObservationIgnored weak var bar: Bar?
    var visible = false // drives the animation
    var joined = false // shown, until it has slid back in
    var look = Look.flat
    var fill = 1.0 // its opacity
    var pushed = false // out of the edge, not at a widget
    var edge = Side.top // that it grows out of
    var corner: Side.Corner? // that it sits in
    var box = CGRect.zero // in its window, from the top left
    var goal = CGRect.zero // where the box is moving to
    var settled = false // it has arrived there
    var span: ClosedRange<CGFloat> = 0...0 // along the edge, from the top or left of the screen
    var ends = Ends()
    /// What lies outside the panel but belongs to it, as menus that slid out: in its window, from the top left
    @ObservationIgnored var extras: [CGRect] = []
}

/// The space next to the bar with the panel in it
private struct PanelStage: View {
    let state: PanelState
    let resized: (PanelKind, CGSize) -> Void

    var body: some View {
        let kind = state.kind, box = state.box, space = state.space
        PanelChrome(state: state) {
            ZStack {
                Group { if kind == .workspace { WorkspacePanel(space: space ?? "") } else { kind.panel } }.fixedSize()
                    .padding(state.edge.edges, state.look == .neck ? NeckShape.neck : 0) // the neck's place
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { resized(kind, $0) }
                    .id("\(kind.rawValue) \(space ?? "")")
                    .transition(.asymmetric(insertion: .opacity, removal: .opacity.animation(.easeOut(duration: 0.08))))
            }
            .frame(width: box.width, height: box.height, alignment: alignment)
            .clipped()
            .allowsHitTesting(state.settled) // a click on its way only keeps it
        }
        .offset(x: box.minX, y: box.minY)
        .background(alignment: .topLeading) {
            // On its way, its place already takes the clicks: as good as invisible, but with
            // nothing there they would go to the window below, and close it
            if !state.settled {
                Color.black.opacity(0.02).frame(width: state.goal.width, height: state.goal.height).offset(x: state.goal.minX, y: state.goal.minY)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay {
            if state.visible, state.settled {
                if kind == .app { MenuFlyouts(state: state) } else if kind.inHub { HubSlideOuts(state: state) }
            }
        }
    }

    /// While the box still grows or shrinks, the content stays at the side that does not move
    private var alignment: Alignment {
        let along = state.corner
        return switch state.edge {
        case .left, .right:
            Alignment(horizontal: state.edge == .left ? .leading : .trailing, vertical: along == .start ? .top : along == .end ? .bottom : .center)
        case .top, .bottom:
            Alignment(horizontal: along == .start ? .leading : along == .end ? .trailing : .center, vertical: state.edge == .top ? .top : .bottom)
        }
    }
}

/// What a panel is drawn on: a floating card, or a shape that slides out of the bar, border,
/// capsule, island or edge
struct PanelChrome<Content: View>: View {
    let state: PanelState
    @ViewBuilder let content: Content

    var body: some View {
        let visible = state.visible, theme = Theme.shared
        if state.look == .card {
            content
                .background { RoundedRectangle(cornerRadius: Style.radius).fill(theme.surface.opacity(0.95)).strokeBorder(theme.border) }
                .opacity(visible ? 1 : 0).offset(y: visible ? 0 : -8)
        } else {
            let away: CGSize = switch state.edge {
            case .top: CGSize(width: 0, height: -1)
            case .bottom: CGSize(width: 0, height: 1)
            case .left: CGSize(width: -1, height: 0)
            case .right: CGSize(width: 1, height: 0)
            }
            content
                .background { back }
                .visualEffect { [visible, away] content, box in
                    content.offset(x: visible ? 0 : away.width * (box.size.width + AttachedShape.flare),
                                   y: visible ? 0 : away.height * (box.size.height + AttachedShape.flare))
                }
        }
    }

    @ViewBuilder private var back: some View {
        let theme = Theme.shared, edge = state.edge, fill = theme.surface.opacity(state.fill)
        switch state.look {
        case .neck:
            let ends = state.ends
            NeckShape(edge: edge, start: ends.start, end: ends.end, before: ends.before, after: ends.after).fill(fill)
                .overlay { NeckShape(edge: edge, start: ends.start, end: ends.end, before: ends.before, after: ends.after, outline: true).stroke(theme.border) }
        case .outlined:
            AttachedShape(edge: edge, corner: state.corner).fill(fill)
                .overlay { AttachedShape(edge: edge, corner: state.corner, outline: true).stroke(theme.border) }
        default:
            AttachedShape(edge: edge, corner: state.corner).fill(fill)
        }
    }
}
