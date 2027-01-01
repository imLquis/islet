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

/// The menus that slid out, each out of the side of the one it came from, as the panel grows out
/// of the bar: to the right while there is room, else to the left. They lie in the panel's window,
/// outside the panel, and report where they are, so that the panel does not close while the mouse
/// is on them.
struct MenuFlyouts: View {
    let state: PanelState
    static let margin: CGFloat = 8
    @State private var sizes: [Int: CGSize] = [:]

    struct Place: Equatable {
        var frame: CGRect
        var leftward = false
        var start = true, end = true // flows into the one before at the top, at the bottom
    }

    var body: some View {
        GeometryReader { window in
            let levels = AppMenus.shared.levels, places = place(levels, in: window.size)
            ZStack(alignment: .topLeading) {
                ForEach(levels.reversed()) { level in // each slides out from under the one before
                    let place = places[level.id] ?? Place(frame: .zero)
                    Flyout(level: level, place: place, state: state, most: window.size.height - 2 * Self.margin)
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { sizes[level.id] = $0 }
                        .opacity(places[level.id] == nil ? 0 : 1) // until it is measured
                        .offset(x: place.frame.minX, y: place.frame.minY)
                        .animation(Style.glide, value: level.owner.title)
                }
            }
            .onChange(of: places.values.map(\.frame), initial: true) { state.extras = places.values.map(\.frame) }
        }
        .onDisappear { state.extras = [] }
    }

    /// Beside the panel, or the one before, and joined to it; as level with the row it came from
    /// as leaves room for the flares
    private func place(_ levels: [MenuLevel], in window: CGSize) -> [Int: Place] {
        var places: [Int: Place] = [:], beside = state.box, leftward = false
        let f = SideShape.flare
        for level in levels {
            guard let size = sizes[level.id], size.width > 0 else { break }
            if !leftward, beside.maxX + size.width > window.width - Self.margin { leftward = true }
            let x = leftward ? max(beside.minX - size.width, Self.margin) : beside.maxX
            // The panel's side is straight from the top; a menu's has a rounded corner there
            let top = beside.minY + f + (level.id == 0 ? 0 : Style.radius), bottom = beside.maxY - (level.id == 0 ? 0 : Style.radius)
            let y = min(max(level.anchor.minY - 6, top), window.height - Self.margin - size.height) // the first row level with the one it came from
            let frame = CGRect(x: x, y: y, width: size.width, height: size.height)
            places[level.id] = Place(frame: frame, leftward: leftward, start: y >= top - 0.5, end: frame.maxY + f <= bottom + 0.5)
            beside = frame
        }
        return places
    }
}

/// One menu that slid out, in the panel's colour, flowing into the one it came from
private struct Flyout: View {
    let level: MenuLevel
    let place: MenuFlyouts.Place
    let state: PanelState
    let most: CGFloat
    @State private var out = false

    var body: some View {
        let theme = Theme.shared, items = level.items, marks = items.contains { !$0.mark.isEmpty }
        let height = items.reduce(0) { $0 + ($1.separator ? MenuItemRow.line : MenuItemRow.row) }
        let list = VStack(alignment: .leading, spacing: 0) {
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
        .frame(minWidth: 220, alignment: .leading)
        .fixedSize()
        let edge: Side = place.leftward ? .right : .left
        Group {
            if height > min(most - 12, 440) {
                ScrollView(.vertical) { list }.scrollIndicators(.never).frame(height: min(most - 12, 440))
            } else {
                list
            }
        }
        .padding(6)
        .opacity(level.read ? 1 : 0)
        .background {
            SideShape(edge: edge, start: place.start, end: place.end).fill(theme.surface.opacity(state.fill))
                .overlay { if state.look != .flat { SideShape(edge: edge, start: place.start, end: place.end, outline: true).stroke(theme.border) } }
        }
        // Out from under the edge it joins, as a panel out of the bar
        .visualEffect { [out, leftward = place.leftward] content, box in content.offset(x: out ? 0 : (leftward ? 1 : -1) * box.size.width) }
        .mask { Rectangle().padding(.vertical, -SideShape.flare) }
        .onAppear { withAnimation(Style.motion) { out = true } }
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
