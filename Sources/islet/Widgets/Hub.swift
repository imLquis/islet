import SwiftUI

/// The hub in the middle of the bar, where moments come out too. Two pages, each a panel kind:
/// Today (the next event, the timer, the reminders) and the controls. Its button opens it at
/// Today. It has one size, set here, and both pages are built to fill it, so switching pages moves
/// nothing, also on a side bar, where the hub is centred on its button. What varies in length
/// slides out of its side instead: lists of networks, devices and outputs, all reminders, the
/// system monitor. Music, the month and the day's events have their own panels.
struct Hub: View {
    let page: PanelKind
    static let width: CGFloat = 500
    /// Of a page, below the tabs: as tall as the controls
    static let height: CGFloat = 262
    static let gap: CGFloat = 10 // between sections

    var body: some View {
        let moments = Moments.shared
        VStack(spacing: Self.gap) {
            HStack(spacing: 2) {
                ForEach(PanelKind.hub, id: \.self) { Tab(page: $0, selected: page) }
                Spacer(minLength: 8)
                LoadReading()
            }
            .frame(height: Style.chip)
            ZStack(alignment: .top) {
                switch page {
                case .controls: ControlsPanel()
                default: Today()
                }
            }
            .frame(height: Self.height, alignment: .top)
            .overlay(alignment: .top) {
                if moments.inHub { // what just happened, while the hub is open: over the page, which keeps its size
                    MomentPanel().frame(maxWidth: .infinity)
                        .background(Theme.shared.surface, in: .rect(cornerRadius: Style.islandRadius))
                        .background(Theme.shared.raised.opacity(0.3), in: .rect(cornerRadius: Style.islandRadius))
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
        }
        .padding(Style.pad)
        .frame(width: Self.width)
        .onDisappear { HubSlides.shared.close() } // on another page, or closed
    }
}

/// One of the hub's pages, by name; the open one in a pill like the workspace in front
private struct Tab: View {
    let page: PanelKind
    let selected: PanelKind
    @State private var hovering = false

    var body: some View {
        let theme = Theme.shared, on = page == selected
        Button { Panels.shared.page(page) } label: {
            Text(page == .controls ? "Controls" : "Today").font(Style.font(Style.body, on ? .bold : .medium))
                .foregroundStyle(on ? theme.bright : hovering ? theme.text : theme.dim)
                .overlay(alignment: .topTrailing) {
                    if page != .controls, !on, Countdown.shared.active { // a timer runs
                        Circle().fill(theme.yellow).frame(width: 5, height: 5).offset(x: 6, y: -1)
                    }
                }
                .padding(.horizontal, 10).frame(height: Style.chip)
                .background(theme.raised.opacity(on ? 0.75 : hovering ? 0.3 : 0), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// How busy the Mac is, measured every two seconds while the hub is open. A click slides the
/// system monitor out.
private struct LoadReading: View {
    @State private var load = Load()

    var body: some View {
        let theme = Theme.shared, open = HubSlides.shared.open == .monitor
        SlideButton(slide: .monitor) {
            HStack(spacing: 6) {
                Image(systemName: "cpu").font(.system(size: 10, weight: .semibold))
                LevelLine(value: load.cpu, color: load.cpu > 0.9 ? theme.red : theme.text).frame(width: 36)
                Text("\(Int((load.cpu * 100).rounded()))%").monospacedDigit().frame(width: 30, alignment: .trailing)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(open ? theme.bright : theme.dim)
            }
            .font(Style.font(Style.small)).foregroundStyle(theme.text)
            .padding(.horizontal, 10).frame(height: Style.chip)
        }
        .help("System Monitor")
        .task {
            load.measure()
            try? await Task.sleep(for: .milliseconds(300)) // CPU needs two readings
            while !Task.isCancelled {
                load.measure()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
}

private struct Line: View {
    var body: some View { Rectangle().fill(Theme.shared.border).frame(height: 1) }
}

/// What's left of today: its events, the timer, the reminders. Reminders come first; events
/// that have not ended fill the rows they leave, so a quiet day leaves little empty. What does not
/// fit slides out.
private struct Today: View {
    var body: some View {
        let reminders = Reminders.shared, theme = Theme.shared, agenda = Agenda.shared, now = Clock.shared.now
        let upcoming = ([agenda.current].compactMap { $0 } + agenda.today.filter { !$0.allDay && $0.end > now && $0.id != agenda.current?.id }).prefix(4)
        // Rows for events and reminders together, after the timer and the line
        let rows = Int((Hub.height - (upcoming.isEmpty ? 0 : Hub.gap) - Style.row - 2 * Hub.gap - 1) / Style.row)
        let items = reminders.items, wanted = max(items.count, reminders.denied || items.isEmpty ? 1 : 0)
        let events = Array(upcoming.prefix(max(min(upcoming.count, rows - wanted), upcoming.isEmpty ? 0 : 1)))
        let room = rows - events.count, shown = items.count > room ? room - 1 : items.count
        VStack(spacing: Hub.gap) {
            if !events.isEmpty {
                VStack(spacing: 0) { ForEach(events) { DashEvent(event: $0) } }
            }
            DashTimer()
            Line()
            VStack(spacing: 0) {
                if reminders.denied {
                    RowButton { Panels.shared.close(); reminders.open() } label: {
                        HStack {
                            Text("islet may not read your reminders").foregroundStyle(theme.dim)
                            Spacer()
                            Text("Allow").foregroundStyle(theme.bright)
                        }
                        .font(Style.font(Style.body))
                    }
                } else if items.isEmpty {
                    Text("Nothing to do").font(Style.font(Style.body)).foregroundStyle(theme.dim)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8).frame(height: Style.row)
                } else {
                    ForEach(items.prefix(shown)) { ReminderRow(item: $0) }
                    if shown < items.count {
                        SlideButton(slide: .reminders) {
                            HStack {
                                Text("and \(items.count - shown) more").foregroundStyle(theme.dim)
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(theme.dim)
                            }
                            .font(Style.font(Style.body)).padding(.leading, 25).padding(.horizontal, 8).frame(height: Style.row)
                        }
                    }
                }
            }
        }
        .onAppear { reminders.show() }
    }
}

/// All open reminders, with a way to the app
struct RemindersList: View {
    let most: CGFloat

    var body: some View {
        let reminders = Reminders.shared, theme = Theme.shared
        SlideList(height: CGFloat(reminders.items.count + 1) * Style.row, most: most, width: 320) {
            HStack {
                Text("Reminders").font(Style.font(Style.small)).foregroundStyle(theme.dim)
                Spacer()
                Button { Panels.shared.close(); reminders.open() } label: {
                    Text("Open").font(Style.font(Style.small, .bold)).foregroundStyle(theme.text)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 8).frame(height: Style.row)
            ForEach(reminders.items) { ReminderRow(item: $0).padding(.horizontal, 8) }
        }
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
        .frame(height: Style.row)
        .transition(.opacity)
    }
}

private struct DashEvent: View {
    let event: AgendaEvent
    var body: some View {
        let theme = Theme.shared, agenda = Agenda.shared
        Button { Panels.shared.close(); agenda.open(event) } label: {
            HStack(spacing: 10) {
                Circle().fill(theme.text).frame(width: 7, height: 7).frame(width: 15) // the theme's, not the calendar's; in line with the reminders' circles
                Text(event.title).foregroundStyle(theme.bright).lineLimit(1)
                Spacer(minLength: 8)
                Text(event.link != nil && event.start.timeIntervalSince(Clock.shared.now) < 15 * 60 ? "Join" : agenda.when(event))
                    .foregroundStyle(event.link != nil ? theme.yellow : theme.dim)
            }
            .font(Style.font(Style.body)).frame(height: Style.row).contentShape(.rect)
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
        .frame(height: Style.row)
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
