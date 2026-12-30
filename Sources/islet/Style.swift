import SwiftUI

/// Every size in one place, so all layouts and panels share one grid.
enum Style {
    static let radius: CGFloat = 12     // panels, frame corners
    static let islandRadius: CGFloat = 10
    static let islandHeight: CGFloat = 28
    static let row: CGFloat = 30        // list rows
    static let pad: CGFloat = 14        // inside panels
    static let gap: CGFloat = 16        // between windows
    static let topBar: CGFloat = 32   // a bar along the top or bottom
    static let chip: CGFloat = 24     // and what lights up on it
    static let barWidth: CGFloat = 40   // and along a side
    static let border: CGFloat = 8      // Capsule, Islands: from the edge
    static let frame: CGFloat = 12      // Frame: the other three edges
    static let motion = Animation.easeOut(duration: 0.18)
    static let glide = Animation.timingCurve(0.2, 0, 0, 1, duration: 0.22) // from widget to widget
    static let small: CGFloat = 11, body: CGFloat = 12, title: CGFloat = 13

    @MainActor static func font(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .custom(Settings.shared.config.font, fixedSize: size).weight(weight)
    }
}

/// Icons from sketchybar-app-font, whose glyphs are ligatures such as ":zen_browser:"
enum AppIcon {
    private static let table: (exact: [String: String], globs: [(String, String)]) = {
        var exact: [String: String] = [:], globs: [(String, String)] = []
        guard let url = Bundle.main.url(forResource: "app-icons", withExtension: "tsv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return (exact, globs) }
        for line in text.split(separator: "\n") {
            let pair = line.split(separator: "\t").map(String.init)
            guard pair.count == 2 else { continue }
            if pair[0].contains("*") { globs.append((pair[0], pair[1])) }
            else if exact[pair[0]] == nil { exact[pair[0]] = pair[1] }
        }
        return (exact, globs)
    }()

    static func glyph(_ app: String) -> String {
        table.exact[app] ?? table.globs.first { fnmatch($0.0, app, 0) == 0 }?.1 ?? ":default:"
    }
}

struct AppGlyph: View {
    let app: String
    var body: some View {
        Text(AppIcon.glyph(app)).font(.custom("sketchybar-app-font", fixedSize: 13)).fixedSize()
    }
}

/// A list row that lights up under the mouse
struct RowButton<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: Label
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            label.frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8).frame(height: Style.row)
                .background(Theme.shared.raised.opacity(hovering ? 0.35 : 0), in: .rect(cornerRadius: 7))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Small dim text above a list
struct PanelHeading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(Style.font(Style.small)).foregroundStyle(Theme.shared.dim).padding(.horizontal, 8).frame(height: 24)
    }
}

/// A round icon button, as in the music panel
struct IconButton: View {
    let symbol: String
    var size: CGFloat = 13
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold)).foregroundStyle(Theme.shared.bright)
                .frame(width: 32, height: 32)
                .background(Theme.shared.raised.opacity(hovering ? 0.35 : 0), in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
