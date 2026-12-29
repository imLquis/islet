import SwiftUI

/// Frame: resting the mouse on the very edge of the screen for a moment opens that edge's
/// panel. A thin invisible window at the middle of the edge notices it, so nothing has to
/// follow the mouse. The bar's own edge has none: there you are on the way to a widget.
struct EdgeStrip: View {
    static let panels: [(edge: Side, kind: PanelKind)] = [(.left, .volume), (.bottom, .music)]
    let kind: PanelKind
    let bar: Bar
    @State private var waiting: Task<Void, Never>?

    static func frame(_ edge: Side, on screen: NSRect) -> NSRect {
        let thick: CGFloat = 2, w = screen.width / 3, h = screen.height / 3
        return switch edge {
        case .left: NSRect(x: screen.minX, y: screen.midY - h / 2, width: thick, height: h)
        case .right: NSRect(x: screen.maxX - thick, y: screen.midY - h / 2, width: thick, height: h)
        case .top: NSRect(x: screen.midX - w / 2, y: screen.maxY - thick, width: w, height: thick)
        case .bottom: NSRect(x: screen.midX - w / 2, y: screen.minY, width: w, height: thick)
        }
    }

    var body: some View {
        Color.clear.contentShape(.rect).onHover { on in
            waiting?.cancel()
            guard on else { return }
            waiting = Task {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, Panels.shared.open == nil, NSEvent.pressedMouseButtons == 0, !covered else { return }
                Panels.shared.push(kind, on: bar)
            }
        }
    }

    /// The app in front fills the whole screen: a game, a film
    private var covered: Bool {
        guard let app = NSWorkspace.shared.frontmostApplication?.processIdentifier, let main = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        let f = bar.screen.frame, screen = CGRect(x: f.minX, y: main.frame.maxY - f.maxY, width: f.width, height: f.height)
        return list.contains { window in
            guard window[kCGWindowOwnerPID as String] as? pid_t == app, let box = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: box) else { return false }
            return frame.contains(screen)
        }
    }
}
