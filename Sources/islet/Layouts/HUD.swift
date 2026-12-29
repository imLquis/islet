import SwiftUI

/// Shows the volume or brightness for a moment when it changes. Out of the bar in Full, out
/// of the border in Frame, floating near the bottom otherwise. Clicks go through it.
@MainActor @Observable final class HUD {
    static let shared = HUD()
    enum Kind { case volume, brightness }
    private(set) var kind = Kind.volume
    @ObservationIgnored private(set) var window: ShellWindow?
    @ObservationIgnored private var state = PanelState()
    @ObservationIgnored private var hiding: Task<Void, Never>?

    func show(_ kind: Kind) {
        guard Panels.shared.open == nil else { return } // the panels have their own sliders
        self.kind = kind
        if window == nil { make() }
        if !state.visible { withAnimation(Style.motion) { state.visible = true } }
        hiding?.cancel()
        hiding = Task {
            try? await Task.sleep(for: .seconds(1.4))
            if !Task.isCancelled { hide() }
        }
    }

    private func hide() {
        let state = state
        withAnimation(Style.motion) { state.visible = false } completion: { [weak self] in
            guard let self, self.state === state, !state.visible else { return } // shown again meanwhile
            window?.orderOut(nil)
            window = nil
        }
    }

    private func make() {
        guard let display = NSScreen.main ?? NSScreen.screens.first else { return }
        let screen = display.frame, opening = Bar.opening(Settings.shared.side(of: display), on: display)
        let layout = Settings.shared.config.layout, state = PanelState()
        state.edge = layout == .full ? .top : .bottom
        state.attached = layout == .full || layout == .frame
        self.state = state
        let window = ShellWindow(frame: .zero, view: PanelChrome(state: state) { HUDContent() }
            .padding(.horizontal, state.attached ? AttachedShape.flare : 0) // it flows out there
            .fixedSize()
            .onGeometryChange(for: CGSize.self) { $0.size } action: { [weak self] size in
                guard let self, self.state === state else { return }
                let middle = layout == .frame ? opening.midX : screen.midX
                let y = switch layout {
                case .full: screen.maxY - Style.topBar - size.height
                case .frame: opening.minY
                case .islands, .capsule: screen.minY + 48
                }
                self.window?.setFrame(NSRect(x: middle - size.width / 2, y: y, width: size.width, height: size.height).integral, display: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading))
        window.level = .popUpMenu
        window.ignoresMouseEvents = true
        window.collectionBehavior.insert(.fullScreenAuxiliary)
        self.window = window
        window.orderFrontRegardless()
    }
}

private struct HUDContent: View {
    var body: some View {
        let theme = Theme.shared, sound = Audio.output, volume = HUD.shared.kind == .volume
        let value = volume ? sound.volume ?? 0 : Brightness.shared.level ?? 0, off = volume && sound.muted
        HStack(spacing: 12) {
            Image(systemName: volume ? sound.symbol : "sun.max.fill").font(.system(size: 13, weight: .medium)).frame(width: 20)
            LevelLine(value: value, color: off ? theme.dim : theme.text).frame(width: 150)
            Text(off ? "off" : "\(Int((value * 100).rounded()))%").font(Style.font(Style.body)).frame(width: 34, alignment: .trailing)
        }
        .foregroundStyle(off ? theme.dim : theme.bright)
        .padding(.horizontal, 14).frame(height: 38)
        .animation(.easeOut(duration: 0.1), value: value)
    }
}
