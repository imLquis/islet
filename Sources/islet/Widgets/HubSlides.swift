import SwiftUI

/// What slides out of the hub's side: one at a time, opened by a click on its row, closed by
/// another click, by the next one, or with the hub
@MainActor @Observable final class HubSlides {
    static let shared = HubSlides()
    enum Kind: String { case wifi, bluetooth, sound, switches, reminders, monitor }
    private(set) var open: Kind?
    private(set) var anchor = CGRect.zero // the row it came from, in the panel's window

    func toggle(_ kind: Kind, from anchor: CGRect) {
        if open == kind { return close() }
        self.anchor = anchor
        open = kind
    }

    func close() { if open != nil { open = nil } }
}

/// A row that slides something out of the hub's side, lit while that is out
struct SlideButton<Label: View>: View {
    let slide: HubSlides.Kind
    @ViewBuilder let label: Label
    @State private var hovering = false
    @State private var frame = CGRect.zero

    var body: some View {
        let open = HubSlides.shared.open == slide
        Button { HubSlides.shared.toggle(slide, from: frame) } label: {
            label.frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.shared.raised.opacity(open ? 0.55 : hovering ? 0.35 : 0), in: .rect(cornerRadius: 7))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: slide == .monitor, vertical: false)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
        .onHover { hovering = $0 }
    }
}

/// The hub's slide-out, in the panel's window
struct HubSlideOuts: View {
    let state: PanelState

    var body: some View {
        let slides = HubSlides.shared
        SlideOuts(state: state, levels: slides.open.map { [SlideLevel(id: 0, key: $0.rawValue, anchor: slides.anchor)] } ?? []) { _, most in
            switch slides.open {
            case .wifi: WifiList(most: most)
            case .bluetooth: BluetoothList(most: most)
            case .sound: SoundList(most: most)
            case .switches: MoreSwitches(most: most)
            case .reminders: RemindersList(most: most)
            case .monitor: MonitorPage(active: true).padding(6).frame(width: 440)
            case nil: EmptyView()
            }
        }
    }
}
