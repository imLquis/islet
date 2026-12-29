import SwiftUI

/// Everything at a glance: time, system load, month, music, and what is next today
struct DashboardPanel: View {
    var body: some View {
        let now = Clock.shared.now, theme = Theme.shared
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 8) {
                Card {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(now.clock).font(Style.font(34, .bold)).foregroundStyle(theme.bright)
                        Text(now.day).font(Style.font(Style.small)).foregroundStyle(theme.dim)
                    }
                    .fixedSize().padding(12).frame(maxWidth: .infinity, alignment: .leading)
                }
                Card { Meters().padding(12).frame(maxHeight: .infinity) }
            }
            .frame(width: 184)
            Card { CalendarPanel().frame(maxHeight: .infinity, alignment: .top) }
            VStack(spacing: 8) {
                Card { MusicPanel() }
                Card { AgendaList(events: Agenda.shared.today.filter { !$0.allDay && $0.end > now }, limit: 2, none: "Nothing more today").padding(8).frame(maxHeight: .infinity, alignment: .top) }
            }
            .frame(width: 290)
        }
        .padding(8)
    }
}

private struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View { content.background(Theme.shared.raised.opacity(0.15), in: .rect(cornerRadius: Style.islandRadius)) }
}

/// Measured every two seconds, and only while it is on screen
private struct Meters: View {
    @State private var load = Load()

    var body: some View {
        VStack(spacing: 12) {
            meter("CPU", "\(Int((load.cpu * 100).rounded()))%", load.cpu)
            meter("Memory", String(format: "%.1f GB", Double(load.memoryUsed) / 1_073_741_824), load.memory)
            meter("Disk", "\(load.diskFree / 1_000_000_000) GB free", load.disk)
        }
        .task {
            load.measure()
            try? await Task.sleep(for: .milliseconds(300)) // CPU needs two readings
            while !Task.isCancelled {
                load.measure()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func meter(_ name: String, _ text: String, _ value: Double) -> some View {
        let theme = Theme.shared
        return VStack(spacing: 6) {
            HStack {
                Text(name).foregroundStyle(theme.dim)
                Spacer()
                Text(text).foregroundStyle(theme.text)
            }
            .font(Style.font(Style.small))
            LevelLine(value: value, color: value > 0.9 ? theme.red : theme.text)
        }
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
