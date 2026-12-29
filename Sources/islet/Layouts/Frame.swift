import SwiftUI

/// A slim bar on the left, and a thin border around the screen
struct FrameBar: View {
    let bar: Bar
    var body: some View {
        VStack(spacing: 6) {
            PanelButton(kind: .dashboard, bar: bar, vertical: true)
            line
            WorkspacesWidget(vertical: true)
            if !WindowManager.shared.popups.isEmpty {
                line
                PopupsWidget(vertical: true)
            }
            line
            PanelButton(kind: .app, bar: bar, vertical: true)
            Spacer(minLength: 0)
            ForEach([PanelKind.music, .agenda, .mic, .volume, .battery, .clock], id: \.self) {
                PanelButton(kind: $0, bar: bar, vertical: true)
            }
            line
            PanelButton(kind: .controls, bar: bar, vertical: true)
            PanelButton(kind: .power, bar: bar, vertical: true)
        }
        .padding(.vertical, Style.border + 4)
        .environment(\.onSurface, true)
        .frame(width: Style.barWidth)
    }

    private var line: some View { Capsule().fill(Theme.shared.raised.opacity(0.4)).frame(width: 16, height: 2) }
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

/// A panel that grows out of the bar: rounded on the right, and flowing into the bar's edge
/// above and below. Near the top or bottom of the screen it sits on the border instead, and
/// flows into that. Each of these flares takes `flare` points of its box.
struct AttachedShape: Shape {
    static let flare = Style.radius
    enum Place { case free, onTop, onBottom, below, above } // out of a bar along the top; of the border at the bottom
    let place: Place

    var padding: EdgeInsets {
        let r = Self.flare
        return switch place {
        case .free: EdgeInsets(top: r, leading: 0, bottom: r, trailing: 0)
        case .below, .above: EdgeInsets(top: 0, leading: r, bottom: 0, trailing: r)
        case .onTop: EdgeInsets(top: 0, leading: 0, bottom: r, trailing: r)
        case .onBottom: EdgeInsets(top: r, leading: 0, bottom: 0, trailing: r)
        }
    }

    func path(in box: CGRect) -> Path {
        if place == .above {
            return AttachedShape(place: .below).path(in: box).applying(CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: -box.maxY))
        }
        if place == .below { // free, with x and y swapped
            return AttachedShape(place: .free).path(in: CGRect(x: 0, y: 0, width: box.height, height: box.width))
                .applying(CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0))
        }
        let r = Self.flare, right = place == .free ? box.maxX : box.maxX - r
        var p = Path()
        p.move(to: .zero)
        p.addArc(center: CGPoint(x: r, y: 0), radius: r, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
        p.addArc(center: CGPoint(x: right - r, y: 2 * r), radius: r, startAngle: .degrees(-90), endAngle: .zero, clockwise: false)
        if place == .free {
            p.addArc(center: CGPoint(x: right - r, y: box.maxY - 2 * r), radius: r, startAngle: .zero, endAngle: .degrees(90), clockwise: false)
            p.addArc(center: CGPoint(x: r, y: box.maxY), radius: r, startAngle: .degrees(-90), endAngle: .degrees(180), clockwise: true)
        } else {
            p.addArc(center: CGPoint(x: right + r, y: box.maxY - r), radius: r, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
            p.addLine(to: CGPoint(x: 0, y: box.maxY))
        }
        p.closeSubpath()
        // On top: the same, upside down
        return place == .onTop ? p.applying(CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: -box.maxY)) : p
    }
}
