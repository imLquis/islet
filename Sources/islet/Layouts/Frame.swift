import SwiftUI

/// A slim bar on one side, and a thin border around the rest of the screen
struct FrameBar: View {
    let bar: Bar
    var body: some View {
        let vertical = bar.side.vertical
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 2))
        let widgets: [PanelKind] = vertical ? [.music, .agenda, .mic, .volume, .battery, .clock] : [.music, .mic, .volume, .battery, .agenda, .clock]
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
/// before and after it. Near a corner of the screen it sits on the next edge instead, and
/// flows into that. Each of these flares takes `flare` points of its box.
struct AttachedShape: Shape {
    static let flare = Style.radius
    enum Fit { case free, start, end } // start: in the top or left corner
    let edge: Side
    var fit = Fit.free

    var padding: EdgeInsets {
        let r = Self.flare, far = fit == .free ? 0 : r, start = fit == .start ? 0 : r, end = fit == .end ? 0 : r
        return switch edge {
        case .left: EdgeInsets(top: start, leading: 0, bottom: end, trailing: far)
        case .right: EdgeInsets(top: start, leading: far, bottom: end, trailing: 0)
        case .top: EdgeInsets(top: 0, leading: start, bottom: far, trailing: end)
        case .bottom: EdgeInsets(top: far, leading: start, bottom: 0, trailing: end)
        }
    }

    func path(in box: CGRect) -> Path {
        // Drawn as if on the left edge, then turned to where it belongs
        let deep = edge.vertical ? box.width : box.height, long = edge.vertical ? box.height : box.width
        let r = Self.flare, right = fit == .free ? deep : deep - r
        var p = Path()
        p.move(to: .zero)
        p.addArc(center: CGPoint(x: r, y: 0), radius: r, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
        p.addArc(center: CGPoint(x: right - r, y: 2 * r), radius: r, startAngle: .degrees(-90), endAngle: .zero, clockwise: false)
        if fit == .free {
            p.addArc(center: CGPoint(x: right - r, y: long - 2 * r), radius: r, startAngle: .zero, endAngle: .degrees(90), clockwise: false)
            p.addArc(center: CGPoint(x: r, y: long), radius: r, startAngle: .degrees(-90), endAngle: .degrees(180), clockwise: true)
        } else {
            p.addArc(center: CGPoint(x: right + r, y: long - r), radius: r, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
            p.addLine(to: CGPoint(x: 0, y: long))
        }
        p.closeSubpath()
        if fit == .start { p = p.applying(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: long)) }
        return switch edge {
        case .left: p
        case .right: p.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: deep, ty: 0))
        case .top: p.applying(CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0))
        case .bottom: p.applying(CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: deep))
        }
    }
}
