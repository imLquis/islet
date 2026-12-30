import SwiftUI

/// The windows of one workspace, as pictures, ordered like their columns
struct WorkspacePanel: View {
    let space: String
    var body: some View {
        let wm = WindowManager.shared, theme = Theme.shared
        let windows = wm.windows.filter { $0.workspace == space && $0.slot == nil }.sorted(by: WindowGrid.order)
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Workspace \(space)").font(Style.font(Style.title, .bold)).foregroundStyle(theme.bright)
                Spacer()
                Text(windows.count == 1 ? "1 window" : "\(windows.count) windows").font(Style.font(Style.small)).foregroundStyle(theme.dim)
            }
            .padding(.horizontal, 8).frame(height: Style.row)
            if windows.isEmpty {
                Text("No windows").font(Style.font(Style.body)).foregroundStyle(theme.dim).padding(.horizontal, 8).frame(height: Style.row)
            } else {
                WindowGrid(windows: windows, columns: 3)
            }
        }
        .padding(8)
        .frame(minWidth: 240)
    }
}

/// Pictures of windows, a few in a row. A click goes to the window, the cross or a middle click
/// closes it, and dragging it onto a workspace in the bar moves it there.
struct WindowGrid: View {
    let windows: [AppWindow]
    let columns: Int
    var showSpace = false

    static func order(_ a: AppWindow, _ b: AppWindow) -> Bool {
        (a.column ?? .max, a.app, a.title) < (b.column ?? .max, b.app, b.title)
    }

    var body: some View {
        let previews = Previews.shared, per = max(min(columns, windows.count), 1)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(stride(from: 0, to: windows.count, by: per)), id: \.self) { start in
                HStack(alignment: .top, spacing: 8) {
                    ForEach(windows[start ..< min(start + per, windows.count)]) { Thumb(window: $0, showSpace: showSpace) }
                }
            }
            if !previews.allowed {
                RowButton { Panels.shared.close(); previews.allow() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "photo").frame(width: 16)
                        Text("Pictures of windows need Screen Recording")
                        Spacer(minLength: 8)
                        Text("Allow").foregroundStyle(Theme.shared.bright)
                    }
                    .font(Style.font(Style.small)).foregroundStyle(Theme.shared.dim)
                }
            }
        }
        .padding(.horizontal, 4)
        .onAppear { previews.show(windows) }
    }
}

private struct Thumb: View {
    static let box = CGSize(width: Previews.width, height: 150)
    let window: AppWindow
    let showSpace: Bool
    @State private var hovering = false

    var body: some View {
        let theme = Theme.shared, wm = WindowManager.shared, shot = window.number.flatMap { Previews.shared.shots[$0] }
        Button { Panels.shared.close(); wm.go(to: window) } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(theme.raised.opacity(0.2))
                    if let shot {
                        Image(decorative: shot, scale: CGFloat(shot.width) / Self.box.width).resizable().interpolation(.high)
                            .aspectRatio(contentMode: .fit).clipShape(.rect(cornerRadius: 6)).padding(4)
                    } else {
                        Text(AppIcon.glyph(window.app)).font(.custom("sketchybar-app-font", fixedSize: 30)).foregroundStyle(theme.dim)
                    }
                }
                .frame(width: Self.box.width, height: Self.box.height)
                .overlay {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(window.focused ? theme.bright.opacity(0.5) : theme.border)
                }
                HStack(spacing: 6) {
                    if showSpace { Text(window.workspace).foregroundStyle(theme.dim) }
                    AppGlyph(app: window.app)
                    Text(window.title.isEmpty ? window.app : window.title).lineLimit(1)
                }
                .font(Style.font(Style.small)).foregroundStyle(window.focused ? theme.bright : theme.text)
                .frame(width: Self.box.width, alignment: .leading)
            }
            .padding(4)
            .background(theme.raised.opacity(hovering ? 0.3 : 0), in: .rect(cornerRadius: 10))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            if hovering {
                Button { wm.close(window) } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.bright)
                        .frame(width: 20, height: 20).background(theme.surface.opacity(0.9), in: .circle)
                        .overlay { Circle().strokeBorder(theme.border) }.contentShape(.circle)
                }
                .buttonStyle(.plain).padding(10).transition(.opacity)
            }
        }
        .overlay { MiddleClick { wm.close(window) } }
        .draggable(window.id) {
            Text(window.title.isEmpty ? window.app : window.title).font(Style.font(Style.small)).lineLimit(1)
                .padding(.horizontal, 10).frame(height: 24).background(theme.surface, in: .capsule).foregroundStyle(theme.bright)
        }
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

/// SwiftUI has no middle-click gesture. Lets every other event through.
struct MiddleClick: NSViewRepresentable {
    let action: () -> Void
    final class Catcher: NSView {
        var action: () -> Void = {}
        override func otherMouseDown(with event: NSEvent) { if event.buttonNumber == 2 { action() } }
        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .otherMouseDown ? super.hitTest(point) : nil
        }
    }
    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.action = action }
}
