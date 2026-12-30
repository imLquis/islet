import SwiftUI

/// At a glance: time and load, the next event, and a timer. It opens from the middle of the
/// bar, where moments come out too. Music, the month and the day's events have their own panels.
struct DashboardPanel: View {
    var body: some View {
        let line = Theme.shared.border
        VStack(spacing: 12) {
            HStack(alignment: .center) {
                DashTime()
                Spacer(minLength: 16)
                DashMeters()
            }
            if let event = Agenda.shared.current { Rectangle().fill(line).frame(height: 1); DashEvent(event: event) }
            Rectangle().fill(line).frame(height: 1)
            DashTimer()
        }
        .padding(16)
        .frame(width: 400)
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
