import SwiftUI

/// Floating islands along a side
struct IslandsBar: View {
    static let margin: CGFloat = 26 // from the ends of the screen
    let bar: Bar
    var body: some View {
        let side = bar.side, vertical = side.vertical
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            WorkspacesWidget(bar: bar, vertical: vertical)
            if !WindowManager.shared.popups.isEmpty {
                Island(bar: bar) { PopupsWidget(vertical: vertical).padding(vertical ? .vertical : .horizontal, 2) }
            }
            Island(.app, bar: bar)
            Spacer(minLength: 0)
            Island(.music, bar: bar)
            Island(.volume, bar: bar)
            Island(.battery, bar: bar)
            Island(.clock, bar: bar)
            Island(.notices, .power, bar: bar)
        }
        .overlay(alignment: side.alignment) { Island(.dashboard, bar: bar) } // in the middle
        .padding(vertical ? .vertical : .horizontal, Self.margin).padding(side.edges, Style.border)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: side.alignment)
    }
}

/// One rounded island. The panels of its widgets hang from the whole island.
private struct Island<Content: View>: View {
    let kinds: [PanelKind]
    let bar: Bar
    @ViewBuilder let content: Content

    init(bar: Bar, @ViewBuilder content: () -> Content) { kinds = []; self.bar = bar; self.content = content() }

    var body: some View {
        if kinds.isEmpty || kinds.contains(where: \.available) {
            let theme = Theme.shared, side = bar.side
            let open = Panels.shared.bar === bar && Panels.shared.open.map { kinds.contains($0.place) } == true
            // The panel hanging from it: a moment, else the one panel
            let state = [Panels.moments.state, Panels.shared.state].first { $0.bar === bar && $0.joined && kinds.contains($0.kind.place) } ?? Panels.shared.state
            let joined = state.bar === bar && !state.pushed && state.joined && kinds.contains(state.kind.place)
            let square: CGFloat = joined && state.visible ? 1 : 0
            content
                .frame(width: side.vertical ? Style.islandHeight : nil, height: side.vertical ? nil : Style.islandHeight)
                .background {
                    SourceShape(edge: side, radius: Style.islandRadius, square: square).fill(theme.surface.opacity(0.9))
                        .overlay {
                            SourceShape(edge: side, radius: Style.islandRadius, square: square, from: -1e5,
                                        to: 1e5, outline: true, open: joined)
                                .stroke(open && !joined ? theme.dim : theme.border)
                        }
                }
                .modifier(Anchor(kinds: kinds, bar: bar))
        }
    }
}

extension Island where Content == IslandButtons {
    init(_ kinds: PanelKind..., bar: Bar) {
        self.kinds = kinds
        self.bar = bar
        content = IslandButtons(kinds: kinds, bar: bar)
    }
}

/// The widgets of one island, close together
private struct IslandButtons: View {
    let kinds: [PanelKind]
    let bar: Bar
    var body: some View {
        let vertical = bar.side.vertical, close = kinds.count > 1
        let layout = vertical ? AnyLayout(VStackLayout(spacing: close ? -6 : 0)) : AnyLayout(HStackLayout(spacing: close ? -12 : 0))
        layout { ForEach(kinds, id: \.self) { PanelButton(kind: $0, bar: bar, vertical: vertical) } }
    }
}
