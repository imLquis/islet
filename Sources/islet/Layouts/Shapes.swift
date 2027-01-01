import SwiftUI

// Each shape is drawn as if on the left edge of the screen, with x going away from that edge and
// y along it, then turned to its own edge.

extension Side {
    /// The side of a view that faces this edge of the screen
    var edges: Edge.Set {
        switch self { case .left: .leading; case .right: .trailing; case .top: .top; case .bottom: .bottom }
    }

    var alignment: Alignment {
        switch self { case .left: .leading; case .right: .trailing; case .top: .top; case .bottom: .bottom }
    }

    /// The box measured as on the left edge: how deep, and how long along the edge
    func measure(_ box: CGRect) -> (deep: CGFloat, long: CGFloat) {
        vertical ? (box.width, box.height) : (box.height, box.width)
    }

    /// A path drawn as on the left edge, turned to this one
    func turn(_ path: Path, deep: CGFloat) -> Path {
        switch self {
        case .left: path
        case .right: path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: deep, ty: 0))
        case .top: path.applying(CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0))
        case .bottom: path.applying(CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: deep))
        }
    }
}

/// A panel that grows out of one edge: rounded on the far side, and flowing into the edge
/// before and after it. In a corner of the screen it sits on the next edge as well, and flows
/// into that instead. These flares lie outside its box. In between, one turns into the other.
/// Its outline leaves out the side on the edge, where it joins what it grows out of.
struct AttachedShape: Shape {
    static let flare = Style.radius
    let edge: Side
    var start: CGFloat // 0: free, 1: in the top or left corner
    var end: CGFloat // and in the bottom or right one
    var outline = false

    init(edge: Side, corner: Side.Corner? = nil, outline: Bool = false) {
        self.edge = edge
        start = corner == .start ? 1 : 0
        end = corner == .end ? 1 : 0
        self.outline = outline
    }

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(start, end) }
        set { (start, end) = (newValue.first, newValue.second) }
    }

    func path(in box: CGRect) -> Path {
        let (deep, long) = edge.measure(box)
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
        if !outline { p.closeSubpath() }
        return edge.turn(p, deep: deep)
    }
}

/// What grows out of the side of a panel, as a menu that slid out of it: rounded on the far side,
/// and flowing into the panel at each end where the panel reaches past it. Where it reaches past
/// the panel, that corner is rounded too. The flares lie outside its box. Its outline leaves out
/// the side where it joins.
struct SideShape: Shape {
    static let flare = AttachedShape.flare
    let edge: Side // .left or .right: the side it joins on
    var start = true, end = true // flows into the panel at the top, at the bottom
    var outline = false

    func path(in box: CGRect) -> Path {
        let (deep, long) = edge.measure(box), r = Style.radius, f = Self.flare
        var p = Path()
        if start {
            p.move(to: CGPoint(x: 0, y: -f))
            p.addArc(center: CGPoint(x: f, y: -f), radius: f, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
        } else {
            p.move(to: CGPoint(x: 0, y: r))
            p.addArc(center: CGPoint(x: r, y: r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        }
        p.addArc(center: CGPoint(x: deep - r, y: r), radius: r, startAngle: .degrees(-90), endAngle: .zero, clockwise: false)
        p.addArc(center: CGPoint(x: deep - r, y: long - r), radius: r, startAngle: .zero, endAngle: .degrees(90), clockwise: false)
        if end {
            p.addArc(center: CGPoint(x: f, y: long + f), radius: f, startAngle: .degrees(-90), endAngle: .degrees(-180), clockwise: true)
        } else {
            p.addArc(center: CGPoint(x: r, y: long - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        }
        if !outline { p.closeSubpath() }
        return edge.turn(p, deep: deep)
    }
}

/// An island or capsule that a panel can grow out of, on its inner side: the one away from the
/// edge of the screen. Its corners there turn square when the panel hangs from all of it, and its
/// outline leaves out the stretch from `from` to `to` along that side, where the panel joins.
struct SourceShape: Shape {
    let edge: Side
    let radius: CGFloat
    var square: CGFloat = 0 // 0: the inner corners are round, 1: square
    var from: CGFloat = 0, to: CGFloat = 0
    var outline = false
    var open = false // leave that stretch out

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(square, AnimatablePair(from, to)) }
        set { (square, from, to) = (newValue.first, newValue.second.first, newValue.second.second) }
    }

    func path(in box: CGRect) -> Path {
        let (deep, long) = edge.measure(box)
        let r = min(radius, deep / 2, long / 2), inner = r * (1 - square)
        let gap = outline && open
        var p = Path()
        p.move(to: CGPoint(x: deep, y: gap ? max(min(to, long - inner), inner) : long - inner))
        p.addLine(to: CGPoint(x: deep, y: long - inner))
        p.addArc(tangent1End: CGPoint(x: deep, y: long), tangent2End: CGPoint(x: 0, y: long), radius: inner)
        p.addArc(tangent1End: CGPoint(x: 0, y: long), tangent2End: .zero, radius: r)
        p.addArc(tangent1End: .zero, tangent2End: CGPoint(x: deep, y: 0), radius: r)
        p.addArc(tangent1End: CGPoint(x: deep, y: 0), tangent2End: CGPoint(x: deep, y: long), radius: inner)
        if gap {
            p.addLine(to: CGPoint(x: deep, y: min(max(from, inner), long - inner)))
        } else {
            p.closeSubpath()
        }
        return edge.turn(p, deep: deep)
    }
}

/// Islands: a panel hanging from its island. A neck as wide as the island goes on from it, then
/// flows into the panel, which is wider, so that it keeps clear of the islands next to it. Where
/// the panel ends in line with the island, the neck is its side and the corner is square.
/// Its outline leaves out the side that joins the island.
struct NeckShape: Shape {
    static let neck: CGFloat = 10 // from the island to the panel
    static let room = neck + Style.radius // the least the panel must reach past the island
    let edge: Side
    var start, end: CGFloat // 1: reaches past the island there, 0: in line with it
    var before, after: CGFloat // how far: the island's start from the panel's, its end from the panel's
    var outline = false

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(start, end), AnimatablePair(before, after)) }
        set { (start, end, before, after) = (newValue.first.first, newValue.first.second, newValue.second.first, newValue.second.second) }
    }

    func path(in box: CGRect) -> Path {
        let (deep, long) = edge.measure(box)
        let n = Self.neck, r = Style.radius, a = before, b = long - after
        var p = Path()
        p.move(to: CGPoint(x: 0, y: a))
        p.addArc(tangent1End: CGPoint(x: n, y: a), tangent2End: CGPoint(x: n, y: a - 1), radius: n * start)
        p.addArc(tangent1End: CGPoint(x: n, y: 0), tangent2End: CGPoint(x: deep, y: 0), radius: r * start)
        p.addArc(tangent1End: CGPoint(x: deep, y: 0), tangent2End: CGPoint(x: deep, y: long), radius: r)
        p.addArc(tangent1End: CGPoint(x: deep, y: long), tangent2End: CGPoint(x: 0, y: long), radius: r)
        p.addArc(tangent1End: CGPoint(x: n, y: long), tangent2End: CGPoint(x: n, y: 0), radius: r * end)
        p.addArc(tangent1End: CGPoint(x: n, y: b), tangent2End: CGPoint(x: 0, y: b), radius: n * end)
        p.addLine(to: CGPoint(x: 0, y: b))
        if !outline { p.closeSubpath() }
        return edge.turn(p, deep: deep)
    }
}
