import SwiftUI

/// Resting the mouse on the middle of an edge of the screen for a moment opens something the
/// bar does not have: the power menu at the right, OmniWM's overview of the workspaces at the
/// bottom. A thin invisible window there notices it, so nothing has to follow the mouse. The
/// bar's own edge has none: there you are on the way to a widget.
struct EdgeStrip: View {
    enum Action { case panel(PanelKind), overview }
    static let edges: [(edge: Side, action: Action, length: CGFloat)] = [(.right, .panel(.power), 240), (.bottom, .overview, 290)]
    let action: Action
    let edge: Side
    let bar: Bar
    @State private var waiting: Task<Void, Never>?
    @State private var done = false // once per visit: the mouse has to leave first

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
            guard on else { done = false; return }
            guard !done else { return }
            waiting = Task {
                // The overview takes the whole screen: a little longer, so that passing by does not open it
                try? await Task.sleep(for: .milliseconds(action.isPanel ? 100 : 250))
                guard !Task.isCancelled, Panels.shared.open == nil, NSEvent.pressedMouseButtons == 0, !bar.covered else { return }
                done = true
                switch action {
                case let .panel(kind): Panels.shared.push(kind, from: edge, on: bar)
                case .overview: WindowManager.shared.overview()
                }
            }
        }
    }
}

extension EdgeStrip.Action {
    var isPanel: Bool { if case .panel = self { true } else { false } }
}
