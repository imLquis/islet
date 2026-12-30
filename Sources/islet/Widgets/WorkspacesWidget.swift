import SwiftUI

struct WorkspacesWidget: View {
    let vertical: Bool
    @Environment(\.onSurface) private var onSurface
    private var wm: WindowManager { .shared }

    var body: some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: onSurface ? 4 : 6)) : AnyLayout(HStackLayout(spacing: onSurface ? 2 : 6))
        layout {
            ForEach(wm.shown) { WorkspaceButton(space: $0, focused: $0.id == wm.focused, vertical: vertical) }
        }
        .animation(Style.motion, value: wm.shown)
        .animation(Style.motion, value: wm.focused)
    }
}

private struct WorkspaceButton: View {
    let space: Workspace
    let focused, vertical: Bool
    @Environment(\.onSurface) private var onSurface
    @State private var hovering = false

    var body: some View {
        let theme = Theme.shared
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        Button { WindowManager.shared.go(to: space.id) } label: {
            layout {
                Text(space.id).font(Style.font(Style.small, .bold)).foregroundStyle(focused ? theme.bright : theme.dim)
                ForEach(space.apps, id: \.self) { AppGlyph(app: $0) }
            }
            .foregroundStyle(focused ? theme.bright : theme.text)
            .padding(vertical ? .vertical : .horizontal, vertical ? 7 : 10)
            .frame(width: vertical ? 28 : nil, height: vertical ? nil : onSurface ? Style.chip : Style.islandHeight)
            .background {
                let shape = RoundedRectangle(cornerRadius: onSurface && !vertical ? Style.chip / 2 : Style.islandRadius)
                if onSurface {
                    shape.fill(theme.raised.opacity(focused ? 0.75 : hovering ? 0.3 : 0))
                } else {
                    shape.fill(focused ? theme.raised : theme.surface.opacity(0.9)).strokeBorder(theme.border)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .transition(.opacity)
    }
}
