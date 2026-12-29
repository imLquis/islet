import SwiftUI

/// A widget that opens a panel. Layouts place the widget; the panel is the same everywhere.
enum PanelKind: String, CaseIterable {
    case dashboard, app, music, mic, volume, battery, agenda, clock, controls, power

    @MainActor @ViewBuilder func widget(vertical: Bool) -> some View {
        switch self {
        case .dashboard: icon("square.grid.2x2.fill")
        case .controls: icon("slider.horizontal.3")
        case .power: icon("power")
        case .app: AppWidget(vertical: vertical)
        case .music: MusicWidget(vertical: vertical)
        case .mic: AudioWidget(audio: .input, vertical: vertical)
        case .volume: AudioWidget(audio: .output, vertical: vertical)
        case .battery: BatteryWidget(vertical: vertical)
        case .agenda: AgendaWidget(vertical: vertical)
        case .clock: ClockWidget(vertical: vertical)
        }
    }

    @MainActor private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.shared.text).frame(width: 18, height: 14)
    }

    @MainActor @ViewBuilder var panel: some View {
        switch self {
        case .dashboard: DashboardPanel()
        case .controls: ControlsPanel()
        case .power: PowerPanel()
        case .app: AppPanel()
        case .music: MusicPanel()
        case .mic, .volume: SoundPanel()
        case .battery: BatteryPanel()
        case .agenda, .clock: DayPanel()
        }
    }

    /// Two widgets can open the same panel; this is the one it counts as
    var shared: PanelKind {
        switch self {
        case .mic: .volume
        case .agenda: .clock
        default: self
        }
    }

    /// Frame: where the panel slides out. Some go with the bar, the others always stay where
    /// they are.
    func place(bar: Side) -> (edge: Side, fit: AttachedShape.Fit) {
        switch self {
        case .app: (bar, .start)
        case .dashboard: (bar, .free)
        case .agenda, .clock: (bar, .end)
        case .mic, .volume: (.left, .free)
        case .power: (.bottom, .start)
        case .music: (.bottom, .free)
        case .controls, .battery: (.bottom, .end)
        }
    }

    /// False while there is nothing to show: no music, no battery
    @MainActor var available: Bool {
        switch self {
        case .app: !WindowManager.shared.frontApp.isEmpty
        case .music: Music.shared.song != nil
        case .battery: Battery.shared.percent != nil
        default: true
        }
    }

    @MainActor func rightClick() {
        switch self {
        case .dashboard, .controls, .app: break
        case .power: PowerAction.lock.run()
        case .music: Music.shared.toggle()
        case .mic: Audio.input.toggleMute()
        case .volume: Audio.output.toggleMute()
        case .battery: Battery.shared.set(lowPower: !Battery.shared.lowPower)
        case .agenda: Agenda.shared.open(Agenda.shared.current)
        case .clock: Agenda.shared.open(nil)
        }
    }
}

/// The widget with its click behaviour
struct PanelButton: View {
    let kind: PanelKind
    let bar: Bar
    let vertical: Bool
    @Environment(\.onSurface) private var onSurface
    @State private var hovering = false

    var body: some View {
        if kind.available {
            let open = Panels.shared.open?.shared == kind.shared && Panels.shared.bar === bar
            kind.widget(vertical: vertical)
                .padding(vertical ? .vertical : .horizontal, vertical ? 7 : 10)
                .frame(width: vertical ? 28 : nil, height: vertical ? nil : onSurface ? Style.chip : Style.islandHeight)
                .background {
                    if onSurface {
                        RoundedRectangle(cornerRadius: vertical ? Style.islandRadius : Style.chip / 2).fill(Theme.shared.raised.opacity(open ? 0.75 : hovering ? 0.3 : 0))
                    }
                }
                .contentShape(.rect)
                .onHover { hovering = $0 }
                .modifier(Anchor(kinds: onSurface ? [kind] : [], bar: bar))
                .onTapGesture { Panels.shared.toggle(kind, on: bar) }
                .overlay(RightClick { Panels.shared.close(); kind.rightClick() })
        }
    }
}

/// Reports where a widget or island is, so that its panels can open there
struct Anchor: ViewModifier {
    let kinds: [PanelKind]
    let bar: Bar
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { box in kinds.forEach { bar.anchors[$0] = box } }
    }
}

/// SwiftUI has no right-click gesture. Lets every other event through.
private struct RightClick: NSViewRepresentable {
    let action: () -> Void
    final class Catcher: NSView {
        var action: () -> Void = {}
        override func rightMouseDown(with event: NSEvent) { action() }
        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .rightMouseDown ? super.hitTest(point) : nil
        }
    }
    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.action = action }
}
