import SwiftUI

/// The hub in the middle of the bar, where moments come out too. Four pages, each a panel kind:
/// at a glance (time and load, the next event), the controls, the timer with the Mac's reminders,
/// and the system monitor. Its button opens it at a glance. All pages are laid out, the open one
/// shown, so the hub is always as big as the biggest: switching pages moves nothing, which matters
/// on a side bar, where the hub is centred on its button. Music, the month and the day's events
/// have their own panels.
struct Hub: View {
    let page: PanelKind

    var body: some View {
        let moments = Moments.shared
        VStack(spacing: 14) {
            HStack(spacing: 0) { ForEach(PanelKind.hub, id: \.self) { Tab(page: $0, selected: page) } }
            ZStack(alignment: .top) {
                ForEach(PanelKind.hub, id: \.self) { kind in
                    let on = kind == page
                    Group {
                        switch kind {
                        case .controls: ControlsPanel()
                        case .timer: Todo(active: on)
                        case .monitor: MonitorPage(active: on)
                        default: Glance()
                        }
                    }
                    .opacity(on ? 1 : 0).allowsHitTesting(on).accessibilityHidden(!on)
                }
            }
            .overlay(alignment: .top) {
                if moments.inHub { // what just happened, while the hub is open: over the page, which keeps its size
                    MomentPanel().frame(maxWidth: .infinity)
                        .background(Theme.shared.surface, in: .rect(cornerRadius: Style.islandRadius))
                        .background(Theme.shared.raised.opacity(0.3), in: .rect(cornerRadius: Style.islandRadius))
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
        }
        .padding(18)
        .frame(width: 560)
    }
}

/// One of the hub's pages, as an icon. The four share the width evenly; the open one sits in a
/// pill like the workspace in front.
private struct Tab: View {
    let page: PanelKind
    let selected: PanelKind
    @State private var hovering = false

    var body: some View {
        let theme = Theme.shared, on = page == selected
        let (symbol, name) = switch page {
        case .controls: ("slider.horizontal.3", "Controls")
        case .timer: ("checklist", "Timer & Reminders")
        case .monitor: ("waveform.path.ecg", "System Monitor")
        default: ("square.grid.2x2", "Overview")
        }
        Button { Panels.shared.page(page) } label: {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                .overlay(alignment: .topTrailing) {
                    if page == .timer, Countdown.shared.active { // a timer runs
                        Circle().fill(theme.yellow).frame(width: 5, height: 5).offset(x: 5, y: -2)
                    }
                }
                .foregroundStyle(on ? theme.bright : hovering ? theme.text : theme.dim)
                .padding(.horizontal, 32).frame(height: 32)
                .background(theme.raised.opacity(on ? 0.75 : hovering ? 0.3 : 0), in: .capsule) // as the workspaces
                .frame(maxWidth: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(name).accessibilityLabel(name)
    }
}

private struct Line: View {
    var body: some View { Rectangle().fill(Theme.shared.border).frame(height: 1) }
}

/// Time and load, the next event, a running timer, and the first reminders
private struct Glance: View {
    var body: some View {
        let reminders = Reminders.shared.items.prefix(3)
        VStack(spacing: 12) {
            HStack(alignment: .center) {
                DashTime()
                Spacer(minLength: 16)
                DashMeters()
            }
            if let event = Agenda.shared.current { Line(); DashEvent(event: event) }
            if Countdown.shared.active { Line(); DashTimer() }
            if !reminders.isEmpty {
                Line()
                VStack(spacing: 0) { ForEach(reminders) { ReminderRow(item: $0) } }
            }
        }
        .onAppear { Reminders.shared.showIfAllowed() }
    }
}

/// The timer, and the reminders still open
private struct Todo: View {
    let active: Bool // shown; else only laid out
    static let shown = 8

    var body: some View {
        let reminders = Reminders.shared, theme = Theme.shared
        VStack(spacing: 10) {
            DashTimer()
            Line()
            HStack {
                Text("Reminders").font(Style.font(Style.small)).foregroundStyle(theme.dim)
                Spacer()
                Button { Panels.shared.close(); reminders.open() } label: {
                    Text(reminders.denied ? "Allow" : "Open").font(Style.font(Style.small, .bold)).foregroundStyle(theme.text)
                }
                .buttonStyle(.plain)
            }
            if reminders.denied {
                Text("islet may not read your reminders").font(Style.font(Style.body)).foregroundStyle(theme.dim)
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: Style.row)
            } else if reminders.items.isEmpty {
                Text("Nothing to do").font(Style.font(Style.body)).foregroundStyle(theme.dim)
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: Style.row)
            } else {
                VStack(spacing: 0) {
                    ForEach(reminders.items.prefix(Self.shown)) { ReminderRow(item: $0) }
                    if reminders.items.count > Self.shown {
                        Text("and \(reminders.items.count - Self.shown) more").font(Style.font(Style.small)).foregroundStyle(theme.dim)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 28).frame(height: 24)
                    }
                }
            }
        }
        .onAppear { if active { reminders.show() } else { reminders.showIfAllowed() } } // asks only when shown
    }
}

/// A click on the circle ticks it off; on the rest, opens Reminders
private struct ReminderRow: View {
    let item: ReminderItem
    @State private var hovering = false

    var body: some View {
        let theme = Theme.shared, when = Reminders.when(item)
        HStack(spacing: 10) {
            Button { Reminders.shared.complete(item) } label: {
                ZStack {
                    Circle().strokeBorder(hovering ? theme.text : theme.raised, lineWidth: 1.5)
                    if hovering { Circle().fill(theme.text.opacity(0.6)).padding(3.5) }
                }
                .frame(width: 15, height: 15).contentShape(.circle)
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            Button { Panels.shared.close(); Reminders.shared.open() } label: {
                HStack {
                    Text(item.title).foregroundStyle(theme.bright).lineLimit(1)
                    Spacer(minLength: 8)
                    if let when { Text(when).foregroundStyle(when == "overdue" ? theme.red : theme.dim) }
                }
                .font(Style.font(Style.body)).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .frame(height: 28)
        .transition(.opacity)
    }
}

private struct DashTime: View {
    var body: some View {
        let now = Clock.shared.now, theme = Theme.shared
        VStack(alignment: .leading, spacing: 1) {
            Text(now.clock).font(Style.font(28, .bold)).foregroundStyle(theme.bright)
            Text(now.day).font(Style.font(Style.small)).foregroundStyle(theme.dim)
        }
    }
}

/// Measured every two seconds, and only while the dashboard is open
private struct DashMeters: View {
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

private struct DashEvent: View {
    let event: AgendaEvent
    var body: some View {
        let theme = Theme.shared, agenda = Agenda.shared
        Button { Panels.shared.close(); agenda.open(event) } label: {
            HStack(spacing: 10) {
                Circle().fill(theme.text).frame(width: 7, height: 7) // the theme's, not the calendar's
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

private struct DashTimer: View {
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

/// A thin line, filled up to the value
struct LevelLine: View {
    let value: Double
    var color = Theme.shared.text
    var body: some View {
        GeometryReader { box in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.shared.raised.opacity(0.5))
                Capsule().fill(color).frame(width: box.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 4)
    }
}
