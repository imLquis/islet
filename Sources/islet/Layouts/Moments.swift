import SwiftUI

/// What just happened, for a few seconds: a volume or brightness change, a new notification,
/// the timer ringing. It slides out of the middle of the bar, where the dashboard is (on a
/// MacBook with the bar along the top, that is the notch), like a panel. Resting the mouse on
/// it keeps it; a click on a notification opens its app. Shown on the screen in front, next to a
/// panel that is open; while the hub is, inside it.
@MainActor @Observable final class Moments {
    static let shared = Moments()
    enum Flash: Equatable { case level(HUD.Kind), notice(Notice), done }
    private(set) var flash: Flash? // the last one, also while it slides back in
    private(set) var inHub = false // shown in the hub, which is open
    @ObservationIgnored var bars: () -> [Bar] = { [] }
    @ObservationIgnored private var expiring: Task<Void, Never>?
    @ObservationIgnored private var held = false

    func show(_ new: Flash) {
        guard Settings.shared.config.island else { return }
        let screen = NSScreen.main
        guard let bar = bars().first(where: { $0.screen == screen }) ?? bars().first else { return }
        flash = new
        if Panels.shared.open?.inHub == true {
            Panels.moments.close()
            withAnimation(Style.motion) { inHub = true }
        } else {
            inHub = false
            Panels.moments.moment(on: bar)
        }
        held = false
        let seconds: Double = switch new { case .level: 1.4; case .notice: 4; case .done: 10 }
        expire(after: seconds)
    }

    private func expire(after seconds: Double) {
        expiring?.cancel()
        expiring = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled, !held { end() }
        }
    }

    /// The mouse on it keeps it
    func hold(_ on: Bool) {
        held = on
        if on { expiring?.cancel() } else { expire(after: 1.5) }
    }

    func tap() {
        guard case let .notice(notice)? = flash else { return end() }
        end()
        Notices.shared.open(notice)
    }

    func end() {
        expiring?.cancel()
        held = false
        Panels.moments.close()
        if inHub { withAnimation(Style.motion) { inHub = false } }
    }
}

/// The moment, drawn as a small panel
struct MomentPanel: View {
    var body: some View {
        let theme = Theme.shared
        Group {
            switch Moments.shared.flash {
            case let .level(kind)?:
                let sound = Audio.output, volume = kind == .volume
                let value = volume ? sound.volume ?? 0 : Brightness.shared.level ?? 0, off = volume && sound.muted
                HStack(spacing: 12) {
                    Image(systemName: volume ? sound.symbol : "sun.max.fill").font(.system(size: 13, weight: .medium)).frame(width: 20)
                    LevelLine(value: value, color: off ? theme.dim : theme.text).frame(width: 150)
                    Text(off ? "off" : "\(Int((value * 100).rounded()))%").font(Style.font(Style.body)).frame(width: 34, alignment: .trailing)
                }
                .foregroundStyle(off ? theme.dim : theme.bright)
                .padding(.horizontal, 14).frame(height: 38)
                .animation(.easeOut(duration: 0.1), value: value)
            case let .notice(notice)?:
                HStack(alignment: .top, spacing: 10) {
                    Group {
                        if let url = notice.url {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
                        } else {
                            Image(systemName: "bell.fill").font(.system(size: 12)).foregroundStyle(theme.text)
                        }
                    }
                    .frame(width: 22, height: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(notice.title.isEmpty ? notice.app : notice.title).font(Style.font(Style.body, .bold)).foregroundStyle(theme.bright)
                        if !notice.text.isEmpty { Text(notice.text).font(Style.font(Style.small)).foregroundStyle(theme.text).lineLimit(2) }
                    }
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12).frame(width: 300)
            case .done?:
                HStack(spacing: 10) {
                    Image(systemName: "timer").font(.system(size: 13, weight: .semibold)).symbolEffect(.bounce, options: .repeat(3))
                    Text("Timer done").font(Style.font(Style.body, .bold))
                }
                .foregroundStyle(theme.yellow).padding(.horizontal, 14).frame(height: 38)
            case nil:
                EmptyView()
            }
        }
        .contentShape(.rect)
        .onHover { Moments.shared.hold($0) }
        .onTapGesture { Moments.shared.tap() }
    }
}
