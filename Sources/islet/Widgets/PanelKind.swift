import SwiftUI

/// A widget that opens a panel. Layouts place the widget; the panel is the same everywhere.
enum PanelKind: String, CaseIterable {
    case volume, clock

    @MainActor @ViewBuilder func widget(vertical: Bool) -> some View {
        switch self {
        case .volume: VolumeWidget(vertical: vertical)
        case .clock: ClockWidget(vertical: vertical)
        }
    }

    @MainActor @ViewBuilder var panel: some View {
        switch self {
        case .volume: VolumePanel()
        case .clock: CalendarPanel()
        }
    }

    @MainActor func rightClick() {
        switch self {
        case .volume: Audio.shared.toggleMute()
        case .clock: NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
        }
    }
}

/// The widget with its click behaviour. Reports where it is, so its panel can open there.
struct PanelButton: View {
    let kind: PanelKind
    let bar: Bar
    let vertical: Bool
    @State private var hovering = false

    var body: some View {
        let open = Panels.shared.open == kind && Panels.shared.bar === bar
        kind.widget(vertical: vertical)
            .padding(vertical ? .vertical : .horizontal, vertical ? 7 : 10)
            .frame(width: vertical ? 28 : nil, height: vertical ? nil : Style.islandHeight)
            .background {
                let shape = RoundedRectangle(cornerRadius: Style.islandRadius), theme = Theme.shared
                if vertical {
                    shape.fill(theme.raised.opacity(open ? 0.75 : hovering ? 0.3 : 0))
                } else {
                    shape.fill(theme.surface.opacity(0.9)).strokeBorder(open ? theme.dim : theme.border)
                }
            }
            .contentShape(.rect)
            .onHover { hovering = $0 }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { bar.anchors[kind] = $0 }
            .onTapGesture { Panels.shared.toggle(kind, on: bar) }
            .overlay(RightClick { Panels.shared.close(); kind.rightClick() })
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
