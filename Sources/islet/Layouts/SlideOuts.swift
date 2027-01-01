import SwiftUI

/// What slid out of a panel: one level, out of the panel's side or out of the level before
struct SlideLevel: Identifiable, Equatable {
    let id: Int // how deep: 0 slid out of the panel, 1 out of that one
    let key: String // what it shows; a new key at the same depth glides there
    let anchor: CGRect // the row it came from, in the panel's window
}

/// Things that slide out of a panel's side, each out of the one before, as the panel grows out of
/// the bar: in its colour, flowing into it, out from under the edge they join. To the right while
/// there is room, else to the left; as level with the row they came from as the flares allow. They
/// lie in the panel's window, outside the panel, and report where they are, so that the panel does
/// not close while the mouse is on them. The panel itself keeps its size.
struct SlideOuts<Content: View>: View {
    let state: PanelState
    let levels: [SlideLevel]
    /// The level's content; the second value is the height it may take at most
    @ViewBuilder let content: (SlideLevel, CGFloat) -> Content
    static var margin: CGFloat { 8 }
    @State private var sizes: [Int: CGSize] = [:]

    struct Place: Equatable {
        var frame: CGRect
        var leftward = false
        var start = true, end = true // flows into the one before at the top, at the bottom
    }

    var body: some View {
        GeometryReader { window in
            let places = place(in: window.size), most = min(window.size.height - 2 * Self.margin - 12, 440)
            ZStack(alignment: .topLeading) {
                ForEach(levels.reversed()) { level in // each slides out from under the one before
                    let place = places[level.id] ?? Place(frame: .zero)
                    Slide(place: place, state: state) { content(level, most) }
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { sizes[level.id] = $0 }
                        .opacity(places[level.id] == nil ? 0 : 1) // until it is measured
                        .offset(x: place.frame.minX, y: place.frame.minY)
                        .animation(Style.glide, value: level.key)
                }
            }
            .onChange(of: places.values.map(\.frame), initial: true) { state.extras = places.values.map(\.frame) }
        }
        .onDisappear { state.extras = [] }
    }

    private func place(in window: CGSize) -> [Int: Place] {
        var places: [Int: Place] = [:], beside = state.box, leftward = false
        let f = SideShape.flare
        for level in levels {
            guard let size = sizes[level.id], size.width > 0 else { break }
            if !leftward, beside.maxX + size.width > window.width - Self.margin { leftward = true }
            let x = leftward ? max(beside.minX - size.width, Self.margin) : beside.maxX
            // The panel's side is straight from the top; a slide-out's has a rounded corner there
            let top = beside.minY + f + (level.id == 0 ? 0 : Style.radius), bottom = beside.maxY - (level.id == 0 ? 0 : Style.radius)
            let y = min(max(level.anchor.minY - 6, top), window.height - Self.margin - size.height) // its first row level with the one it came from
            let frame = CGRect(x: x, y: y, width: size.width, height: size.height)
            places[level.id] = Place(frame: frame, leftward: leftward, start: y >= top - 0.5, end: frame.maxY + f <= bottom + 0.5)
            beside = frame
        }
        return places
    }
}

/// One slide-out, in the panel's colour, flowing into what it came from
private struct Slide<Content: View>: View {
    let place: SlideOuts<Content>.Place
    let state: PanelState
    @ViewBuilder let content: Content
    @State private var out = false

    var body: some View {
        let theme = Theme.shared, edge: Side = place.leftward ? .right : .left
        content
            .padding(6)
            .background {
                SideShape(edge: edge, start: place.start, end: place.end).fill(theme.surface.opacity(state.fill))
                    .overlay { if state.look != .flat { SideShape(edge: edge, start: place.start, end: place.end, outline: true).stroke(theme.border) } }
            }
            // Out from under the edge it joins, as a panel out of the bar
            .visualEffect { [out, leftward = place.leftward] content, box in content.offset(x: out ? 0 : (leftward ? 1 : -1) * box.size.width) }
            .mask { Rectangle().padding(.vertical, -SideShape.flare) }
            .onAppear { withAnimation(Style.motion) { out = true } }
    }
}

/// A list in a slide-out: as tall as its rows, scrolling past the height it may take
struct SlideList<Content: View>: View {
    let height: CGFloat // of its rows
    let most: CGFloat
    var width: CGFloat = 220 // at least
    @ViewBuilder let content: Content

    var body: some View {
        let list = VStack(alignment: .leading, spacing: 0) { content }.frame(minWidth: width, alignment: .leading).fixedSize()
        if height > most {
            ScrollView(.vertical) { list }.scrollIndicators(.never).frame(height: most)
        } else {
            list
        }
    }
}
