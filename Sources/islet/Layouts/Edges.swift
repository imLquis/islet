import SwiftUI

/// Frame: resting the mouse on the very edge of the screen for a moment opens that edge's
/// panel. A thin invisible window at the middle of the edge notices it, so nothing has to
/// follow the mouse. It is about as long as the panel, which so opens where the mouse is.
/// The bar's own edge has none: there you are on the way to a widget.
struct EdgeStrip: View {
    static let panels: [(edge: Side, kind: PanelKind, length: CGFloat)] = [(.left, .volume, 240), (.bottom, .music, 290), (.right, .notices, 240)]
    let kind: PanelKind
    let edge: Side
    let bar: Bar
    @State private var waiting: Task<Void, Never>?

    static func frame(_ edge: Side, _ length: CGFloat, on screen: NSRect) -> NSRect {
        let thick: CGFloat = 2, w = length, h = length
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
                guard !Task.isCancelled, Panels.shared.open == nil, NSEvent.pressedMouseButtons == 0, !bar.covered else { return }
                Panels.shared.push(kind, from: edge, on: bar)
            }
        }
    }
}
