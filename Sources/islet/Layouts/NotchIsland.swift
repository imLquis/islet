import SwiftUI

/// The island at the top middle of the screen. On a screen with a notch it grows out of the
/// notch, black like it. Elsewhere it shows only while something is going on: out of the
/// border in Frame, out of the bar in Full along the top, else as a small floating pill. It shows one thing at a time: first what just changed (volume, a notification, the
/// timer ringing), then what goes on (the timer, music, an event in the next 15 minutes). A
/// second one waits as a dot beside it. Resting the mouse on it, or on the top edge, opens it;
/// a click keeps it open. Moments show on the screen in front.
@MainActor @Observable final class NotchIsland {
    static let shared = NotchIsland()
    enum Flash: Equatable { case level(HUD.Kind), notice(Notice), done }
    enum Live: Equatable { case timer, music, event }
    enum Showing: Equatable { case idle, flash(Flash), live(Live, also: Live?) }
    static let spring = Animation.spring(duration: 0.35, bounce: 0.18)

    private(set) var flash: Flash?
    private(set) var home = NSScreen.main?.uuid // the screen moments show on
    private(set) var open: String? // the screen whose island is open
    @ObservationIgnored private(set) var kept = false
    @ObservationIgnored var box = NSRect.zero // the open island, on its screen
    @ObservationIgnored private var expiring: Task<Void, Never>?
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var leaving: Task<Void, Never>?
    @ObservationIgnored private var held = false
    @ObservationIgnored private var clicks: Any?
    @ObservationIgnored private var ownClicks: Any?

    func start() {
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in
            MainActor.assumeIsolated { NotchIsland.shared.close() }
        }
        ownClicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            MainActor.assumeIsolated {
                let island = NotchIsland.shared
                if event.window?.identifier?.rawValue == "island" { if island.open != nil { island.keep() } } else { island.close() }
            }
            return event
        }
    }

    var showing: Showing {
        if let flash { return .flash(flash) }
        var live: [Live] = []
        if Countdown.shared.active { live.append(.timer) }
        if Music.shared.playing { live.append(.music) }
        if soon != nil { live.append(.event) }
        guard let first = live.first else { return .idle }
        return .live(first, also: live.dropFirst().first)
    }

    /// The next event, from 15 minutes before it starts
    var soon: AgendaEvent? {
        guard let event = Agenda.shared.current, !event.allDay else { return nil }
        let wait = event.start.timeIntervalSince(Clock.shared.now)
        return wait > 0 && wait <= 15 * 60 ? event : nil
    }

    func flash(_ new: Flash) {
        guard Settings.shared.config.island else { return }
        home = NSScreen.main?.uuid ?? home
        if flash != new { withAnimation(Self.spring) { flash = new } }
        let seconds: Double = switch new { case .level: 1.4; case .notice: 4; case .done: 10 }
        expire(after: seconds)
    }

    private func expire(after seconds: Double) {
        expiring?.cancel()
        guard !held else { return }
        expiring = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { withAnimation(Self.spring) { flash = nil } }
        }
    }

    /// The mouse came to the island, or to the top edge, or left it
    func hover(_ screen: String, _ inside: Bool) {
        waiting?.cancel()
        // A notification or the ringing timer stays while the mouse is on it
        if case .notice = flash { return hold(inside) }
        if flash == .done { return hold(inside) }
        guard inside, open == nil else { return }
        waiting = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, NSEvent.pressedMouseButtons & 1 == 0 else { return }
            open(on: screen, keep: false)
        }
    }

    private func hold(_ on: Bool) {
        held = on
        if on { expiring?.cancel() } else if flash != nil { expire(after: 1.5) }
    }

    func tap(_ screen: String) {
        waiting?.cancel()
        switch flash {
        case let .notice(notice)? where open == nil:
            held = false
            withAnimation(Self.spring) { flash = nil }
            Notices.shared.open(notice)
        case .done? where open == nil:
            held = false
            withAnimation(Self.spring) { flash = nil }
        default:
            if open == screen { keep() } else { open(on: screen, keep: true) }
        }
    }

    /// `islet island`: on the screen in front
    func toggle() {
        if open != nil { close() } else if let screen = NSScreen.main?.uuid { open(on: screen, keep: true) }
    }

    private func open(on screen: String, keep: Bool) {
        Panels.shared.close()
        home = screen // what it starts there shows there
        withAnimation(Self.spring) { open = screen }
        kept = keep
        if !keep { closeWhenLeft() }
    }

    private func keep() {
        leaving?.cancel()
        kept = true
    }

    func close() {
        waiting?.cancel()
        leaving?.cancel()
        guard open != nil else { return }
        kept = false
        withAnimation(Self.spring) { open = nil }
    }

    /// When the mouse has been away from it for 0.3 seconds
    private func closeWhenLeft() {
        leaving?.cancel()
        leaving = Task { [weak self] in
            var away = 0
            try? await Task.sleep(for: .milliseconds(150)) // its size is known by then
            while away < 3 {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, let self, self.open != nil else { return }
                away = self.box.insetBy(dx: -24, dy: -24).contains(NSEvent.mouseLocation) || NSEvent.pressedMouseButtons != 0 ? 0 : away + 1
            }
            self?.close()
        }
    }
}

/// The island's window on one screen: transparent where the island is not, so clicks go through
struct IslandStage: View {
    static let size = CGSize(width: 560, height: 400) // room for the open island
    /// What it grows out of
    enum Attach { case notch(CGSize), border, none }
    let screen: String
    let attach: Attach
    let top: CGFloat // how far down from the top of the screen it starts
    let edge: Bool // resting on the top edge opens it
    let frame: NSRect // of the window

    private var notch: CGSize? { if case let .notch(size) = attach { size } else { nil } }
    private var floats: Bool { if case .none = attach { true } else { false } }

    var body: some View {
        let island = NotchIsland.shared, open = island.open == screen
        let showing = island.home == screen ? island.showing : .idle
        ZStack(alignment: .top) {
            if notch == nil, edge, !open, showing == .idle {
                // As good as invisible, but there for the mouse
                Color.black.opacity(0.02).frame(width: 260, height: 2).onHover { island.hover(screen, $0) }
            }
            if notch != nil || open || showing != .idle {
                main(open: open, showing: showing)
                    .overlay(alignment: .trailing) {
                        if !open, case let .live(_, also?) = showing {
                            dot(also).offset(x: height + 8).transition(.scale(scale: 0.4).combined(with: .opacity))
                        }
                    }
                    .padding(.top, top)
                    .transition(.scale(scale: 0.6, anchor: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var height: CGFloat { notch?.height ?? 32 }

    private func main(open: Bool, showing: NotchIsland.Showing) -> some View {
        let island = NotchIsland.shared, theme = Theme.shared
        let round: CGFloat = open || showing.tall ? 22 : floats ? height / 2 : 10
        return ZStack {
            if open {
                IslandOpen(notch: notch).transition(.opacity.animation(.easeOut(duration: 0.15)))
            } else if showing == .idle {
                Color.clear.frame(width: (notch?.width ?? 0) - 4, height: height - 2) // behind the notch
            } else {
                IslandCompact(showing: showing, notch: notch, height: height).transition(.opacity.animation(.easeOut(duration: 0.12)))
            }
        }
        .clipShape(.rect(cornerRadius: floats ? round : 0)) // what fades out stays inside
        .background {
            if !floats {
                NotchShape(radius: round, flare: showing == .idle && !open ? 0 : notch != nil ? 8 : AttachedShape.flare)
                    .fill(notch != nil ? Color.black : theme.surface)
            } else {
                RoundedRectangle(cornerRadius: round, style: .continuous).fill(theme.surface.opacity(0.95))
                    .overlay { RoundedRectangle(cornerRadius: round, style: .continuous).strokeBorder(theme.border) }
            }
        }
        .contentShape(.rect)
        .onHover { island.hover(screen, $0) }
        .onTapGesture { island.tap(screen) }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { box in
            guard island.open == screen else { return }
            island.box = NSRect(x: frame.minX + box.minX, y: frame.maxY - box.maxY, width: box.width, height: box.height)
        }
        .environment(\.colorScheme, .dark)
    }

    /// The second thing going on, beside the island
    private func dot(_ live: NotchIsland.Live) -> some View {
        let theme = Theme.shared
        return Group {
            switch live {
            case .timer: Image(systemName: "timer").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.yellow)
            case .music: Cover(size: height - 12, radius: (height - 12) / 2)
            case .event: Circle().fill(NotchIsland.shared.soon?.color ?? theme.text).frame(width: 8, height: 8)
            }
        }
        .frame(width: height, height: height)
        .background {
            if notch != nil { Circle().fill(.black) } else { Circle().fill(theme.surface.opacity(0.95)).overlay { Circle().strokeBorder(theme.border) } }
        }
        .onTapGesture { NotchIsland.shared.tap(screen) }
    }
}

private extension NotchIsland.Showing {
    /// A notification needs room for its text
    var tall: Bool { if case .flash(.notice) = self { true } else { false } }
}

/// The notch, grown: flat along the top of the screen, flowing into it at both ends, round below
struct NotchShape: Shape {
    var radius: CGFloat
    var flare: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(radius, flare) }
        set { (radius, flare) = (newValue.first, newValue.second) }
    }

    func path(in b: CGRect) -> Path {
        let r = min(radius, b.height / 2, b.width / 2), f = min(flare, b.height / 2)
        var p = Path()
        p.move(to: CGPoint(x: b.minX - f, y: b.minY))
        p.addQuadCurve(to: CGPoint(x: b.minX, y: b.minY + f), control: CGPoint(x: b.minX, y: b.minY))
        p.addArc(tangent1End: CGPoint(x: b.minX, y: b.maxY), tangent2End: CGPoint(x: b.maxX, y: b.maxY), radius: r)
        p.addArc(tangent1End: CGPoint(x: b.maxX, y: b.maxY), tangent2End: CGPoint(x: b.maxX, y: b.minY), radius: r)
        p.addLine(to: CGPoint(x: b.maxX, y: b.minY + f))
        p.addQuadCurve(to: CGPoint(x: b.maxX + f, y: b.minY), control: CGPoint(x: b.maxX, y: b.minY))
        p.closeSubpath()
        return p
    }
}

/// One thing, small: on both sides of the notch, or side by side in the pill
private struct IslandCompact: View {
    let showing: NotchIsland.Showing
    let notch: CGSize?
    let height: CGFloat

    var body: some View {
        if case let .flash(.notice(notice)) = showing {
            NoticeMoment(notice: notice, notch: notch, height: height)
        } else if let notch {
            HStack(spacing: 0) {
                left.frame(width: wing)
                Color.clear.frame(width: notch.width)
                right.frame(width: wing)
            }
            .frame(height: height)
        } else {
            HStack(spacing: 10) { left; right }.padding(.horizontal, 14).frame(height: height)
        }
    }

    private var wing: CGFloat { if case .flash(.level) = showing { 118 } else { 64 } }

    @ViewBuilder private var left: some View {
        let theme = Theme.shared
        switch showing {
        case let .flash(.level(kind)):
            Image(systemName: kind == .volume ? Audio.output.symbol : "sun.max.fill").font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.bright).frame(width: 20)
        case .flash(.done):
            Image(systemName: "timer").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.yellow)
                .symbolEffect(.bounce, options: .repeat(3))
        case .live(.timer, _):
            Image(systemName: "timer").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.yellow)
        case .live(.music, _):
            Cover(size: height - 14, radius: 5)
        case .live(.event, _):
            Circle().fill(NotchIsland.shared.soon?.color ?? theme.text).frame(width: 9, height: 9)
        default: EmptyView()
        }
    }

    @ViewBuilder private var right: some View {
        let theme = Theme.shared
        switch showing {
        case let .flash(.level(kind)):
            let sound = Audio.output, volume = kind == .volume
            let value = volume ? sound.volume ?? 0 : Brightness.shared.level ?? 0, off = volume && sound.muted
            HStack(spacing: 8) {
                LevelLine(value: value, color: off ? theme.dim : theme.bright).frame(width: notch == nil ? 140 : 62)
                Text(off ? "off" : "\(Int((value * 100).rounded()))").font(Style.font(Style.small)).foregroundStyle(off ? theme.dim : theme.bright)
                    .frame(width: 24, alignment: .trailing)
            }
            .animation(.easeOut(duration: 0.1), value: value)
        case .flash(.done):
            Text("Done").font(Style.font(Style.body, .bold)).foregroundStyle(theme.yellow)
        case .live(.timer, _):
            let countdown = Countdown.shared
            TimelineView(.animation(minimumInterval: 1, paused: !countdown.running)) { time in
                Text(Countdown.text(countdown.remaining(at: time.date))).font(Style.font(Style.body, .bold)).monospacedDigit()
                    .foregroundStyle(countdown.running ? theme.yellow : theme.dim)
            }
        case .live(.music, _):
            PlayingBars(playing: Music.shared.playing, color: Music.shared.tint ?? theme.text).frame(width: 20, height: 14)
        case .live(.event, _):
            if let event = NotchIsland.shared.soon {
                let minutes = Int((event.start.timeIntervalSince(Clock.shared.now) / 60).rounded(.up))
                Text("\(minutes)m").font(Style.font(Style.body, .bold)).foregroundStyle(theme.text)
            }
        default: EmptyView()
        }
    }
}

/// A notification: who sent it, and what it says
private struct NoticeMoment: View {
    let notice: Notice
    let notch: CGSize?
    let height: CGFloat

    var body: some View {
        let theme = Theme.shared
        let text = VStack(alignment: .leading, spacing: 2) {
            Text(notice.title.isEmpty ? notice.app : notice.title).font(Style.font(Style.body, .bold)).foregroundStyle(theme.bright)
            if !notice.text.isEmpty { Text(notice.text).font(Style.font(Style.small)).foregroundStyle(theme.text).lineLimit(2) }
        }
        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
        if let notch {
            VStack(spacing: 8) {
                HStack {
                    icon
                    Spacer()
                    Text(notice.app).font(Style.font(Style.small)).foregroundStyle(theme.dim).lineLimit(1).frame(width: 64, alignment: .trailing)
                }
                .frame(width: notch.width + 128, height: height)
                text
            }
            .padding(.horizontal, 16).padding(.bottom, 14)
            .frame(width: notch.width + 160)
        } else {
            HStack(alignment: .top, spacing: 10) { icon; text }.padding(12).frame(width: 340)
        }
    }

    private var icon: some View {
        Group {
            if let url = notice.url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
            } else {
                Image(systemName: "bell.fill").font(.system(size: 12)).foregroundStyle(Theme.shared.text)
            }
        }
        .frame(width: 20, height: 20)
    }
}

/// Open: the dashboard, small: time and load, music, the next event, and the timer. Flat on the
/// island's own colour, parted by thin lines.
private struct IslandOpen: View {
    let notch: CGSize?

    var body: some View {
        let music = Music.shared, line = Theme.shared.border
        VStack(spacing: 12) {
            HStack(alignment: .center) {
                IslandTime()
                Spacer(minLength: 16)
                IslandMeters()
            }
            if music.song != nil { Rectangle().fill(line).frame(height: 1); IslandMusic() }
            if let event = Agenda.shared.current { Rectangle().fill(line).frame(height: 1); IslandEvent(event: event) }
            Rectangle().fill(line).frame(height: 1)
            IslandTimer()
        }
        .padding(.horizontal, 16).padding(.bottom, 12)
        .padding(.top, (notch?.height ?? 0) + 12)
        .frame(width: 400)
    }
}

private struct IslandTime: View {
    var body: some View {
        let now = Clock.shared.now, theme = Theme.shared
        VStack(alignment: .leading, spacing: 1) {
            Text(now.clock).font(Style.font(28, .bold)).foregroundStyle(theme.bright)
            Text(now.day).font(Style.font(Style.small)).foregroundStyle(theme.dim)
        }
    }
}

/// Measured every two seconds, and only while the island is open
private struct IslandMeters: View {
    @State private var load = Load()

    var body: some View {
        VStack(spacing: 6) {
            meter("CPU", load.cpu)
            meter("RAM", load.memory)
            meter("SSD", load.disk)
        }
        .frame(width: 130)
        .task {
            load.measure()
            try? await Task.sleep(for: .milliseconds(300)) // CPU needs two readings
            while !Task.isCancelled {
                load.measure()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func meter(_ name: String, _ value: Double) -> some View {
        let theme = Theme.shared
        return HStack(spacing: 8) {
            Text(name).font(Style.font(10)).foregroundStyle(theme.dim).frame(width: 26, alignment: .leading)
            LevelLine(value: value, color: value > 0.9 ? theme.red : theme.text)
            Text("\(Int((value * 100).rounded()))").font(Style.font(10)).foregroundStyle(theme.text).frame(width: 22, alignment: .trailing)
        }
    }
}

private struct IslandMusic: View {
    var body: some View {
        let music = Music.shared, theme = Theme.shared
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                Button { NotchIsland.shared.close(); music.open() } label: { Cover(size: 44, radius: 8) }.buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 3) {
                    Text(music.song?.title ?? "").font(Style.font(Style.title, .bold)).foregroundStyle(theme.bright)
                    Text(music.song?.artist ?? "").font(Style.font(Style.small)).foregroundStyle(theme.dim)
                }
                .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 0) {
                    IconButton(symbol: "backward.fill") { music.back() }
                    IconButton(symbol: music.playing ? "pause.fill" : "play.fill", size: 15) { music.toggle() }
                    IconButton(symbol: "forward.fill") { music.next() }
                }
            }
            if let length = music.song?.length, length > 0 {
                TimelineView(.animation(minimumInterval: 1, paused: !music.playing)) { time in
                    ProgressLine(value: music.position(at: time.date) / length) { music.seek(to: $0 * length) }
                }
            }
        }
        .onAppear { music.askPosition() }
    }
}

private struct IslandEvent: View {
    let event: AgendaEvent
    var body: some View {
        let theme = Theme.shared, agenda = Agenda.shared
        Button { NotchIsland.shared.close(); agenda.open(event) } label: {
            HStack(spacing: 10) {
                Circle().fill(event.color).frame(width: 8, height: 8)
                Text(event.title).foregroundStyle(theme.bright).lineLimit(1)
                Spacer(minLength: 8)
                Text(event.link != nil && event.start.timeIntervalSince(Clock.shared.now) < 15 * 60 ? "Join" : agenda.when(event))
                    .foregroundStyle(event.link != nil ? theme.yellow : theme.dim)
            }
            .font(Style.font(Style.body)).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct IslandTimer: View {
    static let presets = [1, 5, 10, 25, 45]

    var body: some View {
        let countdown = Countdown.shared, theme = Theme.shared
        HStack(spacing: 8) {
            Image(systemName: "timer").font(.system(size: 13, weight: .semibold))
                .foregroundStyle(countdown.active ? theme.yellow : theme.dim).frame(width: 20)
            if countdown.active {
                TimelineView(.animation(minimumInterval: 1, paused: !countdown.running)) { time in
                    Text(Countdown.text(countdown.remaining(at: time.date))).font(Style.font(18, .bold)).monospacedDigit()
                        .foregroundStyle(countdown.running ? theme.bright : theme.dim)
                }
                Spacer()
                IconButton(symbol: "plus") { countdown.add(60) }
                IconButton(symbol: countdown.running ? "pause.fill" : "play.fill") { countdown.running ? countdown.pause() : countdown.resume() }
                IconButton(symbol: "xmark") { countdown.cancel() }
            } else {
                Text("Timer").font(Style.font(Style.body)).foregroundStyle(theme.dim)
                Spacer()
                ForEach(Self.presets, id: \.self) { minutes in Chip(text: "\(minutes)m") { countdown.start(minutes: minutes) } }
            }
        }
        .frame(height: 32)
    }
}

/// A small rounded button with a word on it
private struct Chip: View {
    let text: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let theme = Theme.shared
        Button(action: action) {
            Text(text).font(Style.font(Style.small, .bold)).foregroundStyle(theme.bright)
                .padding(.horizontal, 9).frame(height: 24)
                .background(theme.raised.opacity(hovering ? 0.55 : 0.3), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Music playing: bars that bounce unevenly, like sound, in the cover's colour. Flat while paused.
/// Core Animation moves them, outside islet, so they cost islet nothing while they play.
struct PlayingBars: NSViewRepresentable {
    let playing: Bool
    let color: Color
    /// Each bar's heights in turn, as parts of the full height, and how long one round takes
    private static let bars: [(levels: [Double], seconds: Double)] = [
        ([0.35, 0.9, 0.5, 1.0, 0.3, 0.75, 0.35], 1.3),
        ([0.8, 0.3, 1.0, 0.45, 0.85, 0.25, 0.8], 1.1),
        ([0.5, 1.0, 0.3, 0.7, 0.95, 0.4, 0.5], 1.5),
        ([0.3, 0.6, 0.85, 0.35, 0.7, 1.0, 0.3], 1.2),
    ]
    private static let width: CGFloat = 3, gap: CGFloat = 2.5, height: CGFloat = 14

    final class Bars: NSView {
        override var intrinsicContentSize: NSSize {
            NSSize(width: CGFloat(PlayingBars.bars.count) * (PlayingBars.width + PlayingBars.gap) - PlayingBars.gap, height: PlayingBars.height)
        }
        override var isFlipped: Bool { true }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Bars, context: Context) -> CGSize? { nsView.intrinsicContentSize }

    func makeNSView(context: Context) -> Bars {
        let view = Bars()
        view.wantsLayer = true
        for i in Self.bars.indices {
            let bar = CALayer()
            bar.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            bar.cornerRadius = Self.width / 2
            bar.frame = CGRect(x: CGFloat(i) * (Self.width + Self.gap), y: 0, width: Self.width, height: Self.height)
            view.layer?.addSublayer(bar)
        }
        return view
    }

    func updateNSView(_ view: Bars, context: Context) {
        let color = NSColor(color).cgColor
        for (i, bar) in (view.layer?.sublayers ?? []).enumerated() {
            bar.backgroundColor = color
            let rest = 0.2
            if playing, bar.animation(forKey: "bounce") == nil {
                let spec = Self.bars[i], bounce = CAKeyframeAnimation(keyPath: "transform.scale.y")
                bounce.values = spec.levels
                bounce.duration = spec.seconds
                bounce.calculationMode = .cubic
                bounce.repeatCount = .infinity
                bounce.timeOffset = Double(i) * 0.37
                bar.transform = CATransform3DMakeScale(1, rest, 1)
                bar.add(bounce, forKey: "bounce")
            } else if !playing {
                bar.removeAnimation(forKey: "bounce")
                bar.transform = CATransform3DMakeScale(1, rest, 1)
            }
        }
    }
}
