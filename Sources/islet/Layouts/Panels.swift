import SwiftUI

/// Opens one panel at a time, next to its widget or at its place in the frame, and closes it on a click elsewhere or
/// when another window or workspace comes to the front.
@MainActor @Observable final class Panels {
    static let shared = Panels()
    private(set) var open: PanelKind?
    @ObservationIgnored private(set) weak var bar: Bar?
    @ObservationIgnored private(set) var window: ShellWindow?
    @ObservationIgnored private var state = PanelState()
    @ObservationIgnored private var clicks: Any?
    @ObservationIgnored private var leaving: Task<Void, Never>?

    func start() {
        // Only sees clicks in other apps, which are the ones that should close it
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in
            MainActor.assumeIsolated { Panels.shared.close() }
        }
        WindowManager.shared.focusChanged = { Panels.shared.close() }
    }

    func toggle(_ kind: PanelKind, on bar: Bar) {
        if open?.shared == kind.shared, self.bar === bar { close() } else { show(kind, on: bar) }
    }

    /// Opened by the mouse at the edge of the screen: closes when the mouse goes away again
    func push(_ kind: PanelKind, on bar: Bar) {
        show(kind, on: bar)
        guard let window else { return }
        let start = NSEvent.mouseLocation
        leaving = Task { [weak self] in
            var inside = false, away = 0
            while away < 3 { // 0.3 seconds
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }
                let mouse = NSEvent.mouseLocation, frame = window.frame
                if frame.contains(mouse) { inside = true }
                // Until it has reached the panel, it may be anywhere on the way there
                let near = (inside ? frame : frame.union(NSRect(origin: start, size: .zero))).insetBy(dx: -24, dy: -24)
                away = near.contains(mouse) || NSEvent.pressedMouseButtons != 0 ? 0 : away + 1
            }
            if self?.window === window { self?.close() }
        }
    }

    func close(animated: Bool = true) {
        leaving?.cancel()
        guard open != nil else { return }
        open = nil
        guard let old = window else { return }
        window = nil
        guard animated else { return old.orderOut(nil) }
        withAnimation(Style.motion) { state.visible = false } completion: { old.orderOut(nil) }
    }

    private func show(_ kind: PanelKind, on bar: Bar) {
        guard kind.available, bar.anchor(kind) != nil else { return }
        leaving?.cancel()
        window?.orderOut(nil)
        self.bar = bar
        open = kind
        let state = PanelState() // its own, as the panel before may still be closing
        if bar.layout == .frame { (state.edge, state.fit) = kind.place(bar: bar.side) }
        self.state = state
        let window = ShellWindow(frame: .zero, view: PanelView(kind: kind, attached: bar.layout == .frame || bar.layout == .full, state: state) { [weak self] size in
            if self?.state === state { self?.resize(to: size) }
        })
        window.level = .popUpMenu
        self.window = window
        window.orderFrontRegardless()
        DispatchQueue.main.async { withAnimation(Style.motion) { state.visible = true } }
    }

    private func resize(to size: CGSize) {
        guard let window, let bar, let open, let anchor = bar.anchor(open) else { return }
        let screen = bar.screen.frame
        var frame = NSRect(origin: .zero, size: size)
        switch bar.layout {
        case .islands: // under the island, centred, but on the screen
            frame.origin.x = min(max(anchor.midX - size.width / 2, screen.minX + 26), screen.maxX - 26 - size.width)
            frame.origin.y = anchor.minY - 8 - size.height
        case .capsule: // under the bar, not past its ends
            frame.origin.x = min(max(anchor.midX - size.width / 2, screen.minX + Style.gap), screen.maxX - Style.gap - size.width)
            frame.origin.y = screen.maxY - Style.border - Style.topBar - 8 - size.height
        case .full: // out of the bar
            frame.origin.x = min(max(anchor.midX - size.width / 2, screen.minX), screen.maxX - size.width)
            frame.origin.y = screen.maxY - Style.topBar - size.height
        case .frame: // at the panel's own place around the frame
            let inside = Bar.opening(bar.side, on: bar.screen)
            frame.origin.x = switch (state.edge, state.fit) {
            case (.left, _), (.top, .start), (.bottom, .start): inside.minX
            case (.right, _), (.top, .end), (.bottom, .end): inside.maxX - size.width
            case (.top, .free), (.bottom, .free): inside.midX - size.width / 2
            }
            frame.origin.y = switch (state.edge, state.fit) {
            case (.top, _), (.left, .start), (.right, .start): inside.maxY - size.height
            case (.bottom, _), (.left, .end), (.right, .end): inside.minY
            case (.left, .free), (.right, .free): inside.midY - size.height / 2
            }
        }
        window.setFrame(frame.integral, display: true)
    }
}

@MainActor @Observable final class PanelState {
    var visible = false // drives the animation
    var edge = Side.top // that it grows out of
    var fit = AttachedShape.Fit.free
}

private struct PanelView: View {
    let kind: PanelKind
    let attached: Bool
    let state: PanelState
    let resized: (CGSize) -> Void

    var body: some View {
        PanelChrome(attached: attached, state: state) { kind.panel }
            .fixedSize()
            .onGeometryChange(for: CGSize.self) { $0.size } action: { resized($0) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// What a panel is drawn on: a floating card, or a shape that slides out of the bar or border
struct PanelChrome<Content: View>: View {
    let attached: Bool
    let state: PanelState
    @ViewBuilder let content: Content

    var body: some View {
        let visible = state.visible, theme = Theme.shared
        if attached {
            let shape = AttachedShape(edge: state.edge, fit: state.fit)
            let away: CGSize = switch state.edge {
            case .top: CGSize(width: 0, height: -1)
            case .bottom: CGSize(width: 0, height: 1)
            case .left: CGSize(width: -1, height: 0)
            case .right: CGSize(width: 1, height: 0)
            }
            content
                .padding(shape.padding)
                .background { shape.fill(theme.surface) }
                .visualEffect { [visible, away] content, box in
                    content.offset(x: visible ? 0 : away.width * box.size.width, y: visible ? 0 : away.height * box.size.height)
                }
        } else {
            content
                .background { RoundedRectangle(cornerRadius: Style.radius).fill(theme.surface.opacity(0.95)).strokeBorder(theme.border) }
                .opacity(visible ? 1 : 0).offset(y: visible ? 0 : -8)
        }
    }
}
