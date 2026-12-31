import SwiftUI

/// A widget that opens a panel. Layouts place the widget; the panel is the same everywhere.
enum PanelKind: String, CaseIterable {
    case dashboard, app, workspace, music, volume, battery, clock, notices, controls, power
    case timer, monitor // with dashboard and controls, the hub's pages
    case moment // what just happened, out of the hub's place

    /// The hub in the middle of the bar: its pages
    static let hub: [PanelKind] = [.dashboard, .controls, .timer, .monitor]
    var inHub: Bool { Self.hub.contains(self) }
    /// Where it opens: the hub's pages and moments in the middle of the bar, the others at their widget
    var place: PanelKind { inHub || self == .moment ? .dashboard : self }

    @MainActor @ViewBuilder func widget(vertical: Bool) -> some View {
        switch self {
        case .dashboard: icon("square.grid.2x2.fill")
        case .controls: icon("slider.horizontal.3")
        case .power: icon("power")
        case .app: AppWidget(vertical: vertical)
        case .music: MusicWidget(vertical: vertical)
        case .volume: SoundWidget(vertical: vertical)
        case .battery: BatteryWidget(vertical: vertical)
        case .clock: ClockWidget(vertical: vertical)
        case .notices: NoticesWidget()
        case .workspace: EmptyView() // the workspaces widget has its own buttons
        case .timer, .monitor, .moment: EmptyView()
        }
    }

    @MainActor private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.shared.text).frame(width: 18, height: 14)
    }

    @MainActor @ViewBuilder var panel: some View {
        switch self {
        case .dashboard, .controls, .timer, .monitor: Hub(page: self)
        case .power: PowerPanel()
        case .app: AppPanel()
        case .music: MusicPanel()
        case .volume: SoundPanel()
        case .battery: BatteryPanel()
        case .clock: DayPanel()
        case .notices: NoticesPanel()
        case .workspace: WorkspacePanel(space: WindowManager.shared.focused)
        case .moment: MomentPanel()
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

    /// Those that switch something leave the panel open, as it shows the change. Those that lead
    /// elsewhere close it.
    @MainActor func rightClick() {
        switch self {
        case .dashboard, .controls, .timer, .monitor, .app, .volume, .workspace, .moment: break // the volume has its own
        case .power: Panels.shared.close(); PowerAction.lock.run()
        case .music: Music.shared.toggle()
        case .battery: Battery.shared.set(lowPower: !Battery.shared.lowPower)
        case .clock: Panels.shared.close(); Agenda.shared.open(Agenda.shared.current)
        case .notices: Notices.shared.clear()
        }
    }
}

/// The widget with its click behaviour
struct PanelButton: View {
    let kind: PanelKind
    let bar: Bar
    let vertical: Bool
    var blank: CGFloat? = nil // nothing to see, this wide: the notch is there
    @Environment(\.onSurface) private var onSurface
    @State private var hovering = false

    var body: some View {
        if kind.available {
            let open = Panels.shared.open?.place == kind && Panels.shared.bar === bar
            Group { if let blank { Color.clear.frame(width: blank - 20) } else { kind.widget(vertical: vertical) } }
                .padding(vertical ? .vertical : .horizontal, vertical ? 7 : 10)
                .frame(width: vertical ? 28 : nil, height: vertical ? nil : onSurface ? Style.chip : Style.islandHeight)
                .background {
                    if onSurface {
                        RoundedRectangle(cornerRadius: vertical ? Style.islandRadius : Style.chip / 2).fill(Theme.shared.raised.opacity(open ? 0.75 : hovering ? 0.3 : 0))
                    }
                }
                .overlay(alignment: mark) {
                    if open, Panels.shared.kept { // a line on the outer side: it stays open
                        Capsule().fill(Theme.shared.bright).frame(width: vertical ? 2 : 14, height: vertical ? 14 : 2)
                            .offset(x: vertical ? (mark == .leading ? -4 : 4) : 0, y: vertical || !onSurface ? 0 : mark == .top ? -3 : 3)
                            .transition(.opacity)
                    }
                }
                .animation(Style.motion, value: Panels.shared.kept)
                .contentShape(.rect)
                .modifier(Anchor(kinds: onSurface ? [kind] : [], bar: bar))
                .onTapGesture { Panels.shared.toggle(kind, on: bar) }
                .overlay { if kind != .volume { RightClick { kind.rightClick() } } }
                .onHover { hovering = $0; Panels.shared.hover(kind, on: bar, $0) } // outside the overlay, which would hide the mouse from it
        }
    }
}

extension PanelButton {
    /// The side of the bar at the edge of the screen
    private var mark: Alignment { bar.side.alignment }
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
struct RightClick: NSViewRepresentable {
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
