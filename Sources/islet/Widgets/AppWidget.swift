import SwiftUI

/// The app in front. Its panel shows that app's windows.
struct AppWidget: View {
    let vertical: Bool
    var body: some View {
        let app = WindowManager.shared.frontApp
        HStack(spacing: 7) {
            AppGlyph(app: app)
            if !vertical { Text(app).font(Style.font(Style.body)).fixedSize() }
        }
        .foregroundStyle(Theme.shared.text)
    }
}

struct AppPanel: View {
    var body: some View {
        let wm = WindowManager.shared, theme = Theme.shared
        let windows = wm.windows.filter { $0.app == wm.frontApp }
            .sorted { ($0.workspace.localizedStandardCompare($1.workspace) == .orderedAscending) || $0.workspace == $1.workspace && WindowGrid.order($0, $1) }
        VStack(alignment: .leading, spacing: 2) {
            Text(wm.frontApp).font(Style.font(Style.title, .bold)).foregroundStyle(theme.bright).padding(.horizontal, 8).frame(height: Style.row)
            if windows.isEmpty {
                Text("No windows").font(Style.font(Style.body)).foregroundStyle(theme.dim).padding(.horizontal, 8).frame(height: Style.row)
            } else {
                WindowGrid(windows: windows, columns: 2, showSpace: true)
            }
        }
        .padding(8)
        .frame(minWidth: 240)
    }
}

/// Icons of the pop-up apps: a click shows or hides one, like its shortcut
struct PopupsWidget: View {
    let vertical: Bool
    var body: some View {
        let wm = WindowManager.shared, theme = Theme.shared
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ForEach(wm.popups) { popup in
                let shown = wm.windows.contains { $0.slot == popup.id && $0.visible }
                Button { wm.toggle(popup) } label: {
                    AppGlyph(app: popup.name).foregroundStyle(shown ? theme.bright : theme.dim)
                        .frame(width: 28, height: 28).contentShape(.rect)
                }
                .buttonStyle(.plain).help(popup.name)
            }
        }
    }
}
