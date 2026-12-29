import SwiftUI

/// One bar along the top. Full: flat, from edge to edge, and panels grow out of it.
/// Capsule: floating and round, in line with the windows below.
struct TopBar: View {
    let bar: Bar
    var body: some View {
        let theme = Theme.shared, capsule = bar.layout == .capsule
        HStack(spacing: 2) {
            PanelButton(kind: .dashboard, bar: bar, vertical: false)
            line
            WorkspacesWidget(vertical: false)
            if !WindowManager.shared.popups.isEmpty {
                line
                PopupsWidget(vertical: false)
            }
            line
            PanelButton(kind: .app, bar: bar, vertical: false)
            Spacer(minLength: 0)
            ForEach([PanelKind.music, .mic, .volume, .battery, .agenda, .clock, .notices, .controls, .power], id: \.self) {
                PanelButton(kind: $0, bar: bar, vertical: false)
            }
        }
        .environment(\.onSurface, true)
        .padding(.horizontal, capsule ? 6 : 10)
        .frame(height: Style.topBar)
        .background {
            if capsule {
                Capsule().fill(theme.surface.opacity(0.95)).strokeBorder(theme.border)
            } else {
                theme.surface
            }
        }
        .padding(.horizontal, capsule ? Style.gap : 0).padding(.top, capsule ? Style.border : 0)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var line: some View {
        Capsule().fill(Theme.shared.raised.opacity(0.4)).frame(width: 2, height: 14).padding(.horizontal, 6)
    }
}

extension EnvironmentValues {
    /// Widgets share one surface and only light up on it, instead of being islands
    @Entry var onSurface = false
}
