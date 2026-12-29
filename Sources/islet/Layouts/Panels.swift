import SwiftUI

/// Opens one panel at a time, where the mouse is: at the widget under it, or at the edge
/// of the screen that was pushed. From one widget to the next the same panel glides along the bar.
/// If the mouse opened it, it closes when the mouse leaves; after a click it stays. Both close on
/// a click elsewhere or when another window or workspace comes to the front.
@MainActor @Observable final class Panels {
    static let shared = Panels()
    private(set) var open: PanelKind?
    @ObservationIgnored private(set) weak var bar: Bar?
    /// As big as the space next to the bar, so that the panel can move in it. Where it is empty,
    /// clicks go to the windows below.
    @ObservationIgnored private(set) var window: ShellWindow?
    @ObservationIgnored private var state = PanelState()
    @ObservationIgnored private var clicks: Any?
    @ObservationIgnored private var waiting: Task<Void, Never>? // until the mouse has rested on a widget
    @ObservationIgnored private var leaving: Task<Void, Never>? // if the panel closes when the mouse leaves

    func start() {
        // Only sees clicks in other apps, which are the ones that should close it
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in
            MainActor.assumeIsolated { Panels.shared.close() }
        }
        WindowManager.shared.focusChanged = { Panels.shared.close() }
    }

    /// A click. On a panel that only came with the mouse it keeps that open, else it opens or closes.
    func toggle(_ kind: PanelKind, on bar: Bar) {
        waiting?.cancel()
        let came = leaving != nil // with the mouse
        stay()
        if open?.shared != kind.shared || self.bar !== bar { show(kind, on: bar) } else if !came { close() }
    }

    /// The mouse came to a widget, or left it. Resting there for a moment opens its panel; just
    /// passing over it does not.
    func hover(_ kind: PanelKind, on bar: Bar, _ inside: Bool) {
        waiting?.cancel()
        guard inside, kind.available, open?.shared != kind.shared || self.bar !== bar else { return }
        waiting = Task {
            try? await Task.sleep(for: .milliseconds(open == nil ? 150 : 80))
            guard !Task.isCancelled, NSEvent.pressedMouseButtons == 0, !bar.covered else { return }
            let kept = open != nil && leaving == nil && self.bar === bar // clicked before: stays open
            show(kind, on: bar)
            if !kept { closeWhenLeft() }
        }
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
                let near = [panel, source].contains { $0.insetBy(dx: -24, dy: -24).contains(mouse) }
                away = near || NSEvent.pressedMouseButtons != 0 ? 0 : away + 1
            }
            self?.close()
        }
    }

    private func stay() {
        leaving?.cancel()
        leaving = nil
    }

    func close(animated: Bool = true) {
        waiting?.cancel()
        stay()
        guard open != nil else { return }
        open = nil
        guard let old = window else { return }
        window = nil
        guard animated else { return old.orderOut(nil) }
        old.ignoresMouseEvents = true
        withAnimation(Style.motion) { state.visible = false } completion: { old.orderOut(nil) }
    }

    private func show(_ kind: PanelKind, on bar: Bar, pushed edge: Side? = nil) {
        guard kind.available, bar.anchor(kind) != nil else { return }
        if open != nil, self.bar === bar, edge == nil, !state.pushed { // from widget to widget
            open = kind
            return withAnimation(Style.glide) { state.kind = kind.shared }
        }
        close()
        self.bar = bar
        open = kind
        let state = PanelState() // its own, as the panel before may still be closing
        state.kind = kind.shared
        state.edge = edge ?? bar.side
        state.pushed = edge != nil
        state.attached = bar.layout == .frame || bar.layout == .full
        self.state = state
        let window = ShellWindow(frame: bar.space(below: kind), view: PanelStage(state: state) { [weak self] kind, size in
            if self?.state === state, state.kind == kind { self?.place(size) }
        })
        window.level = .popUpMenu
        self.window = window
        window.orderFrontRegardless()
    }

    /// The panel's size is known, or has changed
    private func place(_ size: CGSize) {
        guard let window, let bar, let open, let anchor = bar.anchor(open) else { return }
        let space = window.frame, vertical = state.edge.vertical
        let length = vertical ? space.height : space.width, long = vertical ? size.height : size.width
        let middle = state.pushed ? length / 2 : vertical ? space.maxY - anchor.midY : anchor.midX - space.minX
        var start = (middle - long / 2).rounded(), corner: Side.Corner?
        if bar.layout == .frame {
            // Too close to a corner for its flare: into the corner
            let room = 2 * AttachedShape.flare
            if start < room { start = 0; corner = .start } else if start + long > length - room { start = length - long; corner = .end }
        } else {
            let margin: CGFloat = switch bar.layout { case .islands: 26; case .capsule: Style.gap; default: AttachedShape.flare }
            start = max(min(start, length - margin - long), margin)
        }
        let deep = switch state.edge { case .left, .top: 0.0; case .right: space.width - size.width; case .bottom: space.height - size.height }
        let box = CGRect(origin: vertical ? CGPoint(x: deep, y: start) : CGPoint(x: start, y: deep), size: size)
        guard !state.visible else { return withAnimation(Style.glide) { state.box = box; state.corner = corner } }
        state.box = box
        state.corner = corner
        let state = state
        DispatchQueue.main.async { if self.state === state, self.open != nil { withAnimation(Style.motion) { state.visible = true } } }
    }
}

@MainActor @Observable final class PanelState {
    var kind = PanelKind.dashboard
    var visible = false // drives the animation
    var attached = true // to the bar or border, or a floating card
    var pushed = false // out of the border, not at a widget
    var edge = Side.top // that it grows out of
    var corner: Side.Corner? // that it sits in
    var box = CGRect.zero // in its window, from the top left
}

/// The space next to the bar with the panel in it
private struct PanelStage: View {
    let state: PanelState
    let resized: (PanelKind, CGSize) -> Void

    var body: some View {
        let kind = state.kind, box = state.box
        PanelChrome(state: state) {
            ZStack {
                kind.panel.fixedSize()
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { resized(kind, $0) }
                    .id(kind)
                    .transition(.asymmetric(insertion: .opacity, removal: .opacity.animation(.easeOut(duration: 0.08))))
            }
            .frame(width: box.width, height: box.height, alignment: alignment)
            .clipped()
        }
        .offset(x: box.minX, y: box.minY)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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

/// What a panel is drawn on: a floating card, or a shape that slides out of the bar or border
struct PanelChrome<Content: View>: View {
    let state: PanelState
    @ViewBuilder let content: Content

    var body: some View {
        let visible = state.visible, theme = Theme.shared
        if state.attached {
            let away: CGSize = switch state.edge {
            case .top: CGSize(width: 0, height: -1)
            case .bottom: CGSize(width: 0, height: 1)
            case .left: CGSize(width: -1, height: 0)
            case .right: CGSize(width: 1, height: 0)
            }
            content
                .background { AttachedShape(edge: state.edge, corner: state.corner).fill(theme.surface) }
                .visualEffect { [visible, away] content, box in
                    content.offset(x: visible ? 0 : away.width * (box.size.width + AttachedShape.flare),
                                   y: visible ? 0 : away.height * (box.size.height + AttachedShape.flare))
                }
        } else {
            content
                .background { RoundedRectangle(cornerRadius: Style.radius).fill(theme.surface.opacity(0.95)).strokeBorder(theme.border) }
                .opacity(visible ? 1 : 0).offset(y: visible ? 0 : -8)
        }
    }
}
