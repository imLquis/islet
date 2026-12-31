import SwiftUI

/// A slim bar on one side, and a thin border around the rest of the screen
struct FrameBar: View {
    let bar: Bar
    var body: some View {
        BarWidgets(bar: bar)
            .padding(bar.side.vertical ? .vertical : .horizontal, Style.frame + (bar.side.vertical ? 4 : 14)) // along the top or bottom: clear of the round screen corners
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
