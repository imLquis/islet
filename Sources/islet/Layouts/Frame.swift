import SwiftUI

/// A slim bar on the left, and a thin border around the screen
struct FrameBar: View {
    let bar: Bar
    var body: some View {
        VStack(spacing: 6) {
            WorkspacesWidget(vertical: true)
            Spacer(minLength: 0)
            PanelButton(kind: .volume, bar: bar, vertical: true)
            PanelButton(kind: .clock, bar: bar, vertical: true)
        }
        .padding(.vertical, Style.border + 4)
        .frame(width: Style.barWidth)
    }
}

/// One window's part of the border: the screen, minus a rounded hole for the windows
struct FramePiece: View {
    let piece: CGRect
    let screen: CGSize

    var body: some View {
        let hole = CGRect(x: Style.barWidth, y: Style.border, width: screen.width - Style.barWidth - Style.border,
                          height: screen.height - 2 * Style.border)
        Canvas { context, _ in
            context.translateBy(x: -piece.minX, y: -piece.minY)
            var path = Path(CGRect(origin: .zero, size: screen))
            path.addRoundedRect(in: hole, cornerSize: CGSize(width: Style.radius, height: Style.radius))
            context.fill(path, with: .color(Theme.shared.surface), style: FillStyle(eoFill: true))
        }
    }
}

/// A panel that grows out of the bar: rounded on the right, and flowing into the bar's
/// edge above and below, or into the bottom border if it sits on that. The flares take
/// `flare` points: at the top and bottom, or at the top and right.
struct AttachedShape: Shape {
    static let flare = Style.radius
    let onBorder: Bool
    func path(in box: CGRect) -> Path {
        let r = Self.flare
        var p = Path()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addArc(center: CGPoint(x: r, y: 0), radius: r, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
        let right = onBorder ? box.maxX - r : box.maxX
        p.addArc(center: CGPoint(x: right - r, y: 2 * r), radius: r, startAngle: .degrees(-90), endAngle: .zero, clockwise: false)
        if onBorder {
            p.addArc(center: CGPoint(x: right + r, y: box.maxY - r), radius: r, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
            p.addLine(to: CGPoint(x: 0, y: box.maxY))
        } else {
            p.addArc(center: CGPoint(x: right - r, y: box.maxY - 2 * r), radius: r, startAngle: .zero, endAngle: .degrees(90), clockwise: false)
            p.addArc(center: CGPoint(x: r, y: box.maxY), radius: r, startAngle: .degrees(-90), endAngle: .degrees(180), clockwise: true)
        }
        p.closeSubpath()
        return p
    }
}
