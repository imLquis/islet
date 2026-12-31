import SwiftUI

/// Today's events, and the month
struct DayPanel: View {
    var body: some View {
        VStack(spacing: 0) {
            AgendaList(events: Agenda.shared.today, limit: 8, none: "No events today").padding(8)
            Theme.shared.raised.opacity(0.3).frame(height: 1).padding(.horizontal, 16)
            CalendarPanel()
        }
        .frame(width: 290)
    }
}

/// Events of today, one per row. A click opens the event's link, else Calendar.
struct AgendaList: View {
    let events: [AgendaEvent]
    var limit = Int.max
    let none: String

    var body: some View {
        let theme = Theme.shared, now = Clock.shared.now
        VStack(spacing: 0) {
            if Agenda.shared.denied {
                row(nil, "Allow access in System Settings", "", theme.text, theme.dim)
            } else if events.isEmpty {
                row(nil, none, "", theme.dim, theme.raised)
            }
            ForEach(events.prefix(limit)) { event in
                let over = !event.allDay && event.end <= now, on = !event.allDay && event.start <= now && !over
                row(event, event.title, event.allDay ? "All day" : "\(event.start.clock)–\(event.end.clock)",
                    over ? theme.dim : on ? theme.bright : theme.text, over ? theme.raised : on ? theme.bright : theme.text) // the theme's, not the calendar's
            }
        }
    }

    private func row(_ event: AgendaEvent?, _ title: String, _ time: String, _ text: Color, _ dot: Color) -> some View {
        RowButton { Panels.shared.close(); Agenda.shared.open(event) } label: {
            HStack(spacing: 10) {
                Circle().fill(dot).frame(width: 7, height: 7)
                if !time.isEmpty { Text(time).foregroundStyle(Theme.shared.dim).frame(width: 84, alignment: .leading) }
                Text(title).foregroundStyle(text).lineLimit(1)
                Spacer(minLength: 0)
                if event?.link != nil { Image(systemName: "video.fill").font(.system(size: 9)).foregroundStyle(Theme.shared.dim) }
            }
            .font(Style.font(Style.body))
        }
    }
}
