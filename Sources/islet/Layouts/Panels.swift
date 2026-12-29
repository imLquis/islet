import SwiftUI

/// Opens one panel at a time, next to its widget, and closes it on a click elsewhere or
/// when another window or workspace comes to the front.
@MainActor @Observable final class Panels {
    static let shared = Panels()
    private(set) var open: PanelKind?
    @ObservationIgnored private(set) weak var bar: Bar?
    @ObservationIgnored private(set) var window: ShellWindow?
    @ObservationIgnored private var state = PanelState()
    @ObservationIgnored private var clicks: Any?

    func start() {
        // Only sees clicks in other apps, which are the ones that should close it
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in
            MainActor.assumeIsolated { Panels.shared.close() }
        }
        WindowManager.shared.focusChanged = { Panels.shared.close() }
    }

    func toggle(_ kind: PanelKind, on bar: Bar) {
        if open == kind, self.bar === bar { close() } else { show(kind, on: bar) }
    }

    func close(animated: Bool = true) {
        guard open != nil else { return }
        open = nil
        guard let old = window else { return }
        window = nil
        guard animated else { return old.orderOut(nil) }
        withAnimation(Style.motion) { state.visible = false } completion: { old.orderOut(nil) }
    }

    private func show(_ kind: PanelKind, on bar: Bar) {
        guard kind.available, bar.anchor(kind) != nil else { return }
        window?.orderOut(nil)
        self.bar = bar
        open = kind
        let state = PanelState() // its own, as the panel before may still be closing
        state.edge = bar.side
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
        case .frame: // beside the widget, or in the corner if it would nearly touch the next edge
            let r = AttachedShape.flare, inside = Bar.opening(bar.side, on: bar.screen), vertical = bar.side.vertical
            let body = (vertical ? size.height : size.width) - (state.fit == .free ? 2 * r : r) // without the flares
            let fit: AttachedShape.Fit = if vertical {
                anchor.midY - body / 2 < inside.minY + 2 * r ? .end : anchor.midY + body / 2 > inside.maxY - 2 * r ? .start : .free
            } else {
                anchor.midX - body / 2 < inside.minX + 2 * r ? .start : anchor.midX + body / 2 > inside.maxX - 2 * r ? .end : .free
            }
            if fit != state.fit {
                let resizes = fit == .free || state.fit == .free
                state.fit = fit
                if resizes { return } // drawn anew, which brings us back here
            }
            frame.origin.x = switch bar.side {
            case .left: inside.minX
            case .right: inside.maxX - size.width
            case .top, .bottom: fit == .free ? anchor.midX - size.width / 2 : fit == .start ? inside.minX : inside.maxX - size.width
            }
            frame.origin.y = switch bar.side {
            case .top: inside.maxY - size.height
            case .bottom: inside.minY
            case .left, .right: fit == .free ? anchor.midY - size.height / 2 : fit == .end ? inside.minY : inside.maxY - size.height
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
