import SwiftUI

/// One bar along a side. Full: flat, from end to end, and panels grow out of it.
/// Capsule: floating and round, in line with the windows, and panels grow out of it too.
struct FullBar: View {
    let bar: Bar
    var body: some View {
        let capsule = bar.layout == .capsule, side = bar.side, vertical = side.vertical, thick = Bar.thickness(side)
        BarWidgets(bar: bar)
            .padding(vertical ? .vertical : .horizontal, capsule ? 6 : vertical ? 10 : 20) // along the top or bottom: clear of the round screen corners
            .frame(width: vertical ? thick : nil, height: vertical ? nil : thick)
            .background {
                if capsule { CapsuleBack(bar: bar) } else { Theme.shared.surface }
            }
            .padding(vertical ? .vertical : .horizontal, capsule ? Style.gap : 0)
            .padding(side.edges, capsule ? Style.border : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: side.alignment)
    }
}

/// The capsule, open where a panel grows out of it
private struct CapsuleBack: View {
    let bar: Bar
    var body: some View {
        let theme = Theme.shared, state = Panels.shared.state, side = bar.side
        let joined = state.bar === bar && !state.pushed && state.joined
        // The panel's place along the edge, plus its flares, from the capsule's start
        let from = state.span.lowerBound - AttachedShape.flare - Style.gap, to = state.span.upperBound + AttachedShape.flare - Style.gap
        let radius = Bar.thickness(side) / 2
        let moment = Panels.moments.state, momentJoined = moment.bar === bar && moment.joined
        SourceShape(edge: side, radius: radius).fill(theme.surface.opacity(0.95))
            .overlay {
                SourceShape(edge: side, radius: radius, from: from, to: to, outline: true, open: joined).stroke(theme.border)
                    .mask { // a moment's place is left out too
                        Rectangle().overlay {
                            if momentJoined { gap(moment.span, side).blendMode(.destinationOut) }
                        }
                        .compositingGroup()
                    }
            }
    }

    /// Along the capsule's inner side, where a panel joins it
    private func gap(_ span: ClosedRange<CGFloat>, _ side: Side) -> some View {
        GeometryReader { box in
            let from = span.lowerBound - Style.gap, to = span.upperBound - Style.gap, size = box.size
            switch side {
            case .top: Rectangle().frame(width: to - from, height: 3).position(x: (from + to) / 2, y: size.height - 1)
            case .bottom: Rectangle().frame(width: to - from, height: 3).position(x: (from + to) / 2, y: 1)
            case .left: Rectangle().frame(width: 3, height: to - from).position(x: size.width - 1, y: (from + to) / 2)
            case .right: Rectangle().frame(width: 3, height: to - from).position(x: 1, y: (from + to) / 2)
            }
        }
    }
}

/// The widgets of Full, Capsule and Frame, on one surface
struct BarWidgets: View {
    let bar: Bar
    var body: some View {
        let vertical = bar.side.vertical
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 2))
        layout {
            WorkspacesWidget(bar: bar, vertical: vertical)
            if !WindowManager.shared.popups.isEmpty {
                line(vertical)
                PopupsWidget(vertical: vertical)
            }
            line(vertical)
            PanelButton(kind: .app, bar: bar, vertical: vertical)
            Spacer(minLength: 0)
            ForEach([PanelKind.music, .volume, .battery, .clock, .notices], id: \.self) { PanelButton(kind: $0, bar: bar, vertical: vertical) }
            if vertical { line(vertical) }
            PanelButton(kind: .power, bar: bar, vertical: vertical)
        }
        .overlay { PanelButton(kind: .dashboard, bar: bar, vertical: vertical, blank: bar.notch) } // in the middle
        .environment(\.onSurface, true)
    }

    private func line(_ vertical: Bool) -> some View {
        Capsule().fill(Theme.shared.raised.opacity(0.4)).frame(width: vertical ? 16 : 2, height: vertical ? 2 : 14)
            .padding(.horizontal, vertical ? 0 : 6)
    }
}

extension EnvironmentValues {
    /// Widgets share one surface and only light up on it, instead of being islands
    @Entry var onSurface = false
}
