import SwiftUI

/// Floating islands along the top
struct IslandsBar: View {
    let bar: Bar
    var body: some View {
        HStack(spacing: 10) {
            Island(.dashboard, bar: bar)
            WorkspacesWidget(vertical: false)
            if !WindowManager.shared.popups.isEmpty { Island(bar: bar) { PopupsWidget(vertical: false).padding(.horizontal, 2) } }
            Island(.app, bar: bar)
            Spacer(minLength: 0)
            Island(.music, bar: bar)
            Island(.mic, .volume, bar: bar)
            Island(.battery, bar: bar)
            Island(.agenda, bar: bar)
            Island(.clock, bar: bar)
            Island(.notices, .controls, .power, bar: bar)
        }
        .padding(.horizontal, 26).padding(.top, 8)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// One rounded island. The panels of its widgets open centred under the whole island.
private struct Island<Content: View>: View {
    let kinds: [PanelKind]
    let bar: Bar
    @ViewBuilder let content: Content

    init(bar: Bar, @ViewBuilder content: () -> Content) { kinds = []; self.bar = bar; self.content = content() }

    var body: some View {
        if kinds.isEmpty || kinds.contains(where: \.available) {
            let theme = Theme.shared, open = Panels.shared.bar === bar && Panels.shared.open.map(kinds.contains) == true
            content
                .frame(height: Style.islandHeight)
                .background {
                    RoundedRectangle(cornerRadius: Style.islandRadius).fill(theme.surface.opacity(0.9)).strokeBorder(open ? theme.dim : theme.border)
                }
                .modifier(Anchor(kinds: kinds, bar: bar))
        }
    }
}

extension Island where Content == HStack<ForEach<[PanelKind], PanelKind, PanelButton>> {
    init(_ kinds: PanelKind..., bar: Bar) {
        self.kinds = kinds
        self.bar = bar
        content = HStack(spacing: kinds.count > 1 ? -12 : 0) { ForEach(kinds, id: \.self) { PanelButton(kind: $0, bar: bar, vertical: false) } }
    }
}
