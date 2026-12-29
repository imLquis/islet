import SwiftUI

/// Opens one panel at a time, next to its widget, and closes it on a click elsewhere or
/// when another window or workspace comes to the front.
@MainActor @Observable final class Panels {
    static let shared = Panels()
    private(set) var open: PanelKind?
    @ObservationIgnored private(set) weak var bar: Bar?
    fileprivate(set) var visible = false // drives the animation
    @ObservationIgnored private(set) var window: ShellWindow?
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
        withAnimation(Style.motion) { visible = false } completion: { old.orderOut(nil) }
    }

    private func show(_ kind: PanelKind, on bar: Bar) {
        guard let anchor = bar.anchor(kind) else { return }
        window?.orderOut(nil)
        self.bar = bar
        open = kind
        visible = false
        // Panels are up to about 400 high: one this low would nearly touch the bottom border
        let look: PanelLook = bar.layout == .islands ? .floating
            : anchor.midY - bar.screen.frame.minY < 200 ? .onBorder : .attached
        let window = ShellWindow(frame: .zero, view: PanelView(kind: kind, look: look) { [weak self] size in
            self?.resize(to: size)
        })
        window.level = .popUpMenu
        self.window = window
        if let size = window.contentView?.fittingSize, size.width > 0 { resize(to: size) }
        window.orderFrontRegardless()
        DispatchQueue.main.async { withAnimation(Style.motion) { self.visible = true } }
    }

    private func resize(to size: CGSize) {
        guard let window, let bar, let open, let anchor = bar.anchor(open) else { return }
        let screen = bar.screen.frame
        var frame = NSRect(origin: .zero, size: size)
        switch bar.layout {
        case .islands: // under the island, centred, but on the screen
            frame.origin.x = min(max(anchor.midX - size.width / 2, screen.minX + 10), screen.maxX - 26 - size.width)
            frame.origin.y = anchor.minY - 8 - size.height
        case .frame: // beside the widget, inside the border
            frame.origin.x = screen.minX + Style.barWidth
            frame.origin.y = min(max(anchor.midY - size.height / 2, screen.minY + Style.border), screen.maxY - Style.border - size.height)
        }
        window.setFrame(frame.integral, display: true)
    }
}

private enum PanelLook { case floating, attached, onBorder }

private struct PanelView: View {
    let kind: PanelKind
    let look: PanelLook
    let resized: (CGSize) -> Void

    var body: some View {
        let visible = Panels.shared.visible, theme = Theme.shared
        Group {
            if look != .floating {
                let onBorder = look == .onBorder
                kind.panel
                    .padding(.top, AttachedShape.flare)
                    .padding(onBorder ? .trailing : .bottom, AttachedShape.flare)
                    .background { AttachedShape(onBorder: onBorder).fill(theme.surface) }
                    .visualEffect { [visible] content, box in content.offset(x: visible ? 0 : -box.size.width) }
            } else {
                kind.panel
                    .background { RoundedRectangle(cornerRadius: Style.radius).fill(theme.surface.opacity(0.95)).strokeBorder(theme.border) }
                    .padding(1)
                    .opacity(visible ? 1 : 0).offset(y: visible ? 0 : -8)
            }
        }
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { resized($0) }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
