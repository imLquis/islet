import SwiftUI

/// The app in front. Its panel shows that app's menus.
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

/// The app's menus, as a list, the app's own first. Resting on one slides its items out beside
/// the panel, and a submenu slides out beside those: the panel itself keeps its size.
struct AppPanel: View {
    var body: some View {
        let wm = WindowManager.shared, theme = Theme.shared, menus = AppMenus.shared
        VStack(alignment: .leading, spacing: 0) {
            if menus.menus.isEmpty { // no menu bar, or no Accessibility
                Text(wm.frontApp).font(Style.font(Style.title, .bold)).foregroundStyle(theme.bright).padding(.horizontal, 8).frame(height: Style.row)
                Text(AXIsProcessTrusted() ? "No menus" : "Menus need Accessibility").font(Style.font(Style.small)).foregroundStyle(theme.dim)
                    .padding(.horizontal, 8).frame(height: 24)
            } else {
                ForEach(menus.menus) { menu in
                    MenuItemRow(item: menu, depth: 0, marks: false, bold: menu.id == menus.menus.first?.id)
                }
            }
        }
        .padding(8)
        .frame(minWidth: 200, alignment: .leading)
        .onAppear { menus.load() }
    }
}

/// The app's menus that slid out, one out of the other
struct MenuFlyouts: View {
    let state: PanelState

    var body: some View {
        let levels = AppMenus.shared.levels
        SlideOuts(state: state, levels: levels.map { SlideLevel(id: $0.id, key: $0.owner.title, anchor: $0.anchor) }) { slide, most in
            if let level = levels.first(where: { $0.id == slide.id }) { MenuList(level: level, most: most) }
        }
    }
}

/// One menu's items
private struct MenuList: View {
    let level: MenuLevel
    let most: CGFloat

    var body: some View {
        let theme = Theme.shared, items = level.items, marks = items.contains { !$0.mark.isEmpty }
        SlideList(height: items.reduce(0) { $0 + ($1.separator ? MenuItemRow.line : MenuItemRow.row) }, most: most) {
            if level.read && items.isEmpty {
                Text("Empty").font(Style.font(Style.body)).foregroundStyle(theme.dim).padding(.horizontal, 8).frame(height: MenuItemRow.row)
            }
            ForEach(items) { item in
                if item.separator {
                    Rectangle().fill(theme.border).frame(height: 1).padding(.horizontal, 8).frame(height: MenuItemRow.line)
                } else {
                    MenuItemRow(item: item, depth: level.id + 1, marks: marks)
                }
            }
        }
        .opacity(level.read ? 1 : 0)
    }
}

/// A menu or item: its title, its shortcut or ›, dim when it can not be chosen. Resting on one
/// with a submenu slides that out; a click runs the others.
private struct MenuItemRow: View {
    static let row: CGFloat = 26, line: CGFloat = 9
    let item: MenuEntry
    let depth: Int
    let marks: Bool
    var bold = false
    @State private var hovering = false
    @State private var frame = CGRect.zero

    var body: some View {
        let theme = Theme.shared, levels = AppMenus.shared.levels
        let open = levels.count > depth && levels[depth].owner.element == item.element
        Button { AppMenus.shared.pick(item, depth: depth, anchor: frame) } label: {
            HStack(spacing: 6) {
                if marks { Text(item.mark).frame(width: 14, alignment: .leading) }
                Text(item.title).font(Style.font(bold ? Style.title : Style.body, bold ? .bold : .medium)).lineLimit(1)
                Spacer(minLength: 24)
                if item.submenu {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(open ? theme.bright : theme.dim)
                } else if !item.shortcut.isEmpty {
                    Text(item.shortcut).foregroundStyle(theme.dim)
                }
            }
            .font(Style.font(Style.body))
            .foregroundStyle(item.enabled ? theme.bright : theme.dim.opacity(0.6))
            .padding(.horizontal, 8).frame(height: Self.row)
            .background(theme.raised.opacity(!item.enabled ? 0 : open ? 0.55 : hovering ? 0.35 : 0), in: .rect(cornerRadius: 7))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        .onHover { inside in
            hovering = inside
            AppMenus.shared.hover(item, depth: depth, anchor: frame, inside: inside)
        }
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
