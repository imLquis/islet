import SwiftUI

/// A slim bar on one side, and a thin border around the rest of the screen
struct FrameBar: View {
    let bar: Bar
    var body: some View {
        let vertical = bar.side.vertical
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 2))
        let widgets: [PanelKind] = vertical ? [.music, .agenda, .mic, .volume, .battery, .clock, .notices] : [.music, .mic, .volume, .battery, .agenda, .clock, .notices]
        layout {
            PanelButton(kind: .dashboard, bar: bar, vertical: vertical)
            line(vertical)
            WorkspacesWidget(vertical: vertical)
            if !WindowManager.shared.popups.isEmpty {
                line(vertical)
                PopupsWidget(vertical: vertical)
            }
            line(vertical)
            PanelButton(kind: .app, bar: bar, vertical: vertical)
            Spacer(minLength: 0)
            ForEach(widgets, id: \.self) { PanelButton(kind: $0, bar: bar, vertical: vertical) }
            if vertical { line(vertical) }
            PanelButton(kind: .controls, bar: bar, vertical: vertical)
            PanelButton(kind: .power, bar: bar, vertical: vertical)
        }
        .padding(vertical ? .vertical : .horizontal, Style.border + 4)
        .environment(\.onSurface, true)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func line(_ vertical: Bool) -> some View {
        Capsule().fill(Theme.shared.raised.opacity(0.4)).frame(width: vertical ? 16 : 2, height: vertical ? 2 : 14)
            .padding(.horizontal, vertical ? 0 : 6)
    }
}

/// One window's part of the border: the screen, minus a rounded hole for the windows
struct FramePiece: View {
    let piece: CGRect
    let screen: CGSize
    let inset: NSEdgeInsets

    var body: some View {
        let hole = CGRect(x: inset.left, y: inset.top, width: screen.width - inset.left - inset.right,
                          height: screen.height - inset.top - inset.bottom)
        Canvas { context, _ in
            context.translateBy(x: -piece.minX, y: -piece.minY)
            var path = Path(CGRect(origin: .zero, size: screen))
            path.addRoundedRect(in: hole, cornerSize: CGSize(width: Style.radius, height: Style.radius))
            context.fill(path, with: .color(Theme.shared.surface), style: FillStyle(eoFill: true))
        }
    }
}

/// A panel that grows out of one edge: rounded on the far side, and flowing into the edge
/// before and after it. In a corner of the screen it sits on the next edge as well, and flows
/// into that instead. These flares lie outside its box. In between, one turns into the other.
struct AttachedShape: Shape {
    static let flare = Style.radius
    let edge: Side
    var start: CGFloat // 0: free, 1: in the top or left corner
    var end: CGFloat // and in the bottom or right one

    init(edge: Side, corner: Side.Corner? = nil) {
        self.edge = edge
        start = corner == .start ? 1 : 0
        end = corner == .end ? 1 : 0
    }

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(start, end) }
        set { (start, end) = (newValue.first, newValue.second) }
    }

    func path(in box: CGRect) -> Path {
        // Drawn as if on the left edge, then turned to where it belongs
        let deep = edge.vertical ? box.width : box.height, long = edge.vertical ? box.height : box.width
        // How round it is there, and how far it flows along the next edge
        func radii(_ corner: CGFloat) -> (round: CGFloat, flow: CGFloat) {
            (Self.flare * max(1 - 2 * corner, 0), Self.flare * max(2 * corner - 1, 0))
        }
        let (a, flowA) = radii(start), (b, flowB) = radii(end)
        var p = Path()
        p.move(to: CGPoint(x: 0, y: -a))
        p.addArc(center: CGPoint(x: a, y: -a), radius: a, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
        if flowA > 0 {
            p.addArc(center: CGPoint(x: deep + flowA, y: flowA), radius: flowA, startAngle: .degrees(-90), endAngle: .degrees(-180), clockwise: true)
        } else {
            p.addArc(center: CGPoint(x: deep - a, y: a), radius: a, startAngle: .degrees(-90), endAngle: .zero, clockwise: false)
        }
        if flowB > 0 {
            p.addArc(center: CGPoint(x: deep + flowB, y: long - flowB), radius: flowB, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
        } else {
            p.addArc(center: CGPoint(x: deep - b, y: long - b), radius: b, startAngle: .zero, endAngle: .degrees(90), clockwise: false)
        }
        p.addArc(center: CGPoint(x: b, y: long + b), radius: b, startAngle: .degrees(-90), endAngle: .degrees(-180), clockwise: true)
        p.closeSubpath()
        return switch edge {
        case .left: p
        case .right: p.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: deep, ty: 0))
        case .top: p.applying(CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0))
        case .bottom: p.applying(CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: deep))
        }
    }
}
