import SwiftUI

struct AgendaWidget: View {
    let vertical: Bool
    var body: some View {
        let agenda = Agenda.shared, theme = Theme.shared, event = agenda.current
        let soon = event.map { $0.start.timeIntervalSince(Clock.shared.now) <= 600 } ?? false
        if vertical {
            Image(systemName: "calendar").font(.system(size: 13, weight: .medium)).foregroundStyle(soon ? theme.bright : theme.text)
                .overlay(alignment: .topTrailing) {
                    if let event { Circle().fill(event.color).frame(width: 6, height: 6).offset(x: 3, y: -2) }
                }
                .frame(height: 16)
        } else {
            HStack(spacing: 7) {
                Circle().fill(event?.color ?? theme.raised).frame(width: 6, height: 6)
                Text(agenda.denied ? "Calendar access is off" : event?.title ?? "No events")
                    .foregroundStyle(event == nil ? theme.dim : soon ? theme.bright : theme.text)
                    .lineLimit(1).frame(maxWidth: 180).fixedSize()
                if let event { Text(agenda.when(event)).foregroundStyle(soon ? theme.text : theme.dim).fixedSize() }
            }
            .font(Style.font(Style.body))
        }
    }
}

struct AgendaPanel: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Clock.shared.now.day).font(Style.font(Style.title, .bold)).foregroundStyle(Theme.shared.bright)
                .padding(.horizontal, 8).frame(height: Style.row)
            AgendaList(events: Agenda.shared.today, none: "No events today")
        }
        .padding(8)
        .frame(width: 320)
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
                    over ? theme.dim : on ? theme.bright : theme.text, over ? theme.raised : event.color)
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
