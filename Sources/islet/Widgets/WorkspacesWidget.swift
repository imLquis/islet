import SwiftUI

/// Resting on a workspace opens its panel with pictures of its windows; a click goes there.
/// A window's picture dropped on one moves the window there.
struct WorkspacesWidget: View {
    let bar: Bar
    let vertical: Bool
    @Environment(\.onSurface) private var onSurface
    private var wm: WindowManager { .shared }

    var body: some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: onSurface ? 4 : 6)) : AnyLayout(HStackLayout(spacing: onSurface ? 2 : 6))
        layout {
            ForEach(wm.shown) { WorkspaceButton(bar: bar, space: $0, focused: $0.id == wm.focused, vertical: vertical) }
        }
        .animation(Style.motion, value: wm.shown)
        .animation(Style.motion, value: wm.focused)
    }
}

private struct WorkspaceButton: View {
    let bar: Bar
    let space: Workspace
    let focused, vertical: Bool
    @Environment(\.onSurface) private var onSurface
    @State private var hovering = false
    @State private var target = false // a window is dragged over it

    var body: some View {
        let theme = Theme.shared, open = Panels.shared.open == .workspace && Panels.shared.space == space.id && Panels.shared.bar === bar
        let lit = hovering || open || target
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
                    shape.fill(theme.raised.opacity(focused ? 0.75 : lit ? 0.3 : 0))
                } else {
                    shape.fill(focused ? theme.raised : theme.surface.opacity(0.9)).strokeBorder(target ? theme.bright : theme.border)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { bar.spaces[space.id] = $0 }
        .onHover { hovering = $0; Panels.shared.hover(.workspace, on: bar, $0, space: space.id) }
        .dropDestination(for: String.self) { ids, _ in
            for id in ids where WindowManager.shared.windows.contains(where: { $0.id == id && $0.workspace != space.id }) {
                WindowManager.shared.move(id, to: space.id)
            }
            return !ids.isEmpty
        } isTargeted: { target = $0 }
        .transition(.opacity)
    }
}
