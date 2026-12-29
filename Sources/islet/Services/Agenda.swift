import EventKit
import SwiftUI

struct AgendaEvent: Identifiable, Equatable {
    let id, title: String
    let start, end: Date
    let allDay: Bool
    let color: Color
    let link: URL?
}

/// Today's events, and the one to show in the bar: the one going on, else the next one in
/// the coming 12 hours. Without cancelled and declined events.
@MainActor @Observable final class Agenda {
    static let shared = Agenda()
    private(set) var today: [AgendaEvent] = []
    private(set) var current: AgendaEvent?
    private(set) var denied = false
    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var allowed = false

    func start() {
        store.requestFullAccessToEvents { granted, _ in
            Task { @MainActor in
                let agenda = Agenda.shared
                agenda.allowed = granted
                agenda.denied = !granted
                agenda.refresh()
            }
        }
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
            MainActor.assumeIsolated { Agenda.shared.refresh() }
        }
    }

    /// Also called every minute, by the clock
    func refresh() {
        guard allowed, let day = Calendar.current.dateInterval(of: .day, for: .now) else { return }
        let now = Date()
        let list = events(from: day.start, to: day.end).sorted { ($0.allDay ? 0 : 1, $0.start) < ($1.allDay ? 0 : 1, $1.start) }
        let soon = events(from: now, to: now.addingTimeInterval(12 * 3600)).filter { !$0.allDay }
        // Several at once: the one that started last is the one you are in now
        let shown = soon.filter { $0.start <= now }.max { $0.start < $1.start } ?? soon.min { $0.start < $1.start }
        if list != today { today = list }
        if shown != current { current = shown }
    }

    /// "14 min left", "until 14:30", "in 12 min", "15:00", "tomorrow 09:00"
    func when(_ event: AgendaEvent) -> String {
        let now = Clock.shared.now
        func minutes(to date: Date) -> Int { Int((date.timeIntervalSince(now) / 60).rounded(.up)) }
        if event.start <= now {
            let left = minutes(to: event.end)
            return left <= 15 ? "\(left) min left" : "until \(event.end.clock)"
        }
        let wait = minutes(to: event.start)
        if wait <= 1 { return "now" }
        if wait < 60 { return "in \(wait) min" }
        return (Calendar.current.isDateInToday(event.start) ? "" : "tomorrow ") + event.start.clock
    }

    func open(_ event: AgendaEvent?) {
        if denied {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
        } else {
            NSWorkspace.shared.open(event?.link ?? URL(fileURLWithPath: "/System/Applications/Calendar.app"))
        }
    }

    private func events(from start: Date, to end: Date) -> [AgendaEvent] {
        store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil)).filter { event in
            event.status != .canceled && event.endDate > start && event.startDate < end
                && event.attendees?.first(where: { $0.isCurrentUser })?.participantStatus != .declined
        }.map { event in
            let title = (event.title ?? "").split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
            return AgendaEvent(id: "\(event.eventIdentifier ?? "")\(event.startDate.timeIntervalSince1970)", title: title.isEmpty ? "Untitled" : title,
                               start: event.startDate, end: event.endDate, allDay: event.isAllDay,
                               color: event.calendar?.cgColor.map { Color(cgColor: $0) } ?? .gray, link: Self.link(event))
        }
    }

    /// A web link: the event's own, else the first meeting link in its location or notes
    private static func link(_ event: EKEvent) -> URL? {
        if let url = event.url, url.scheme == "https" || url.scheme == "http" { return url }
        let meeting = /https:\/\/[^\s<>"]*(?:zoom\.us|meet\.google\.com|teams\.microsoft\.com|teams\.live\.com|webex\.com|facetime\.apple\.com|whereby\.com|meet\.jit\.si)\/[^\s<>"]*/
        return [event.location, event.notes].compactMap { $0?.firstMatch(of: meeting).map { String($0.0) } }.first.flatMap(URL.init(string:))
    }
}

extension Date {
    private static let clockFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "HH:mm"
        return f
    }()
    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "EEEE d MMMM"
        return f
    }()
    var clock: String { Self.clockFormat.string(from: self) }
    var day: String { Self.dayFormat.string(from: self) }
}
