import SwiftUI

/// The time, with the event that is on or comes next
struct ClockWidget: View {
    let vertical: Bool

    var body: some View {
        let now = Clock.shared.now, theme = Theme.shared, agenda = Agenda.shared, event = agenda.current
        let soon = event.map { $0.start.timeIntervalSince(now) <= 600 } ?? false
        Group {
            if vertical {
                VStack(spacing: 6) {
                    Image(systemName: "calendar").font(.system(size: 13, weight: .medium)).foregroundStyle(soon ? theme.bright : theme.text)
                        .overlay(alignment: .topTrailing) {
                            if event != nil { Circle().fill(soon ? theme.bright : theme.text).frame(width: 6, height: 6).offset(x: 3, y: -2) }
                        }
                    VStack(spacing: 1) {
                        Text(now, format: .verbatim("\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))", timeZone: .current, calendar: .current))
                        Text(now, format: .verbatim("\(minute: .twoDigits)", timeZone: .current, calendar: .current)).foregroundStyle(theme.dim)
                    }
                    .font(Style.font(Style.title, .semibold))
                }
            } else {
                HStack(spacing: 14) {
                    if let event {
                        HStack(spacing: 7) {
                            Circle().fill(soon ? theme.bright : theme.text).frame(width: 6, height: 6) // the theme's, not the calendar's
                            Text(event.title).foregroundStyle(soon ? theme.bright : theme.text).lineLimit(1).frame(maxWidth: 180).fixedSize()
                            Text(agenda.when(event)).foregroundStyle(soon ? theme.text : theme.dim)
                        }
                        .font(Style.font(Style.body))
                    }
                    Text(Self.long.string(from: now)).font(Style.font(Style.body, .semibold))
                }
            }
        }
        .foregroundStyle(theme.bright)
        .monospacedDigit()
        .fixedSize()
    }

    private static let long: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "EEE d MMM  HH:mm"
        return f
    }()
}

/// The month, with today marked. The arrows go through the months, the name goes back.
struct CalendarPanel: View {
    @State private var offset = 0
    private static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "en_GB")
        c.firstWeekday = 2
        return c
    }()

    var body: some View {
        let theme = Theme.shared, calendar = Self.calendar, today = Clock.shared.now
        let month = calendar.date(byAdding: .month, value: offset, to: calendar.dateInterval(of: .month, for: today)!.start)!
        let blank = (calendar.component(.weekday, from: month) + 5) % 7
        let days = calendar.range(of: .day, in: .month, for: month)!.count
        let marked = offset == 0 ? calendar.component(.day, from: today) : 0

        VStack(spacing: 6) {
            HStack {
                arrow("chevron.left", -1)
                Button { offset = 0 } label: {
                    Text(month, format: .dateTime.month(.wide).year().locale(calendar.locale!))
                        .font(Style.font(Style.title, .bold)).foregroundStyle(theme.bright)
                        .frame(maxWidth: .infinity).contentShape(.rect)
                }
                .buttonStyle(.plain)
                arrow("chevron.right", 1)
            }
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"], id: \.self) {
                        Text($0).font(Style.font(Style.small)).foregroundStyle(theme.dim).frame(width: 32, height: 24)
                    }
                }
                ForEach(0..<(blank + days + 6) / 7, id: \.self) { week in
                    GridRow {
                        ForEach(0..<7, id: \.self) { column in
                            let day = week * 7 + column - blank + 1
                            Text((1...days).contains(day) ? "\(day)" : "")
                                .font(Style.font(Style.body, day == marked ? .bold : .medium))
                                .foregroundStyle(day == marked ? theme.surface : column > 4 ? theme.dim : theme.text)
                                .frame(width: 26, height: 26)
                                .background(day == marked ? theme.bright : .clear, in: .rect(cornerRadius: 8))
                                .frame(width: 32, height: Style.row)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, Style.pad).padding(.top, 10).padding(.bottom, 6)
    }

    private func arrow(_ symbol: String, _ step: Int) -> some View {
        Button { offset += step } label: {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.shared.dim)
                .frame(width: 32, height: 26).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
