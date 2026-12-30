import EventKit
import SwiftUI

struct ReminderItem: Identifiable, Equatable {
    let id, title: String
    let due: Date?
    let allDay: Bool // due on a day, not at a time
    let color: Color
}

/// The Mac's open reminders: overdue and today's first, then the later ones, then those without
/// a date. Asks for access only when they are first shown. Ticking one off here ticks it off
/// in Reminders.
@MainActor @Observable final class Reminders {
    static let shared = Reminders()
    private(set) var items: [ReminderItem] = []
    private(set) var denied = false
    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var watching = false

    /// When the list is shown
    func show() {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess: load()
        case .notDetermined:
            store.requestFullAccessToReminders { granted, _ in
                Task { @MainActor in
                    Reminders.shared.denied = !granted
                    if granted { Reminders.shared.load() }
                }
            }
        default: denied = true
        }
    }

    /// When some are shown in passing: only if islet may already read them, without asking
    func showIfAllowed() {
        if EKEventStore.authorizationStatus(for: .reminder) == .fullAccess { load() }
    }

    func complete(_ item: ReminderItem) {
        guard let reminder = store.calendarItem(withIdentifier: item.id) as? EKReminder else { return }
        reminder.isCompleted = true
        try? store.save(reminder, commit: true)
        withAnimation(Style.motion) { items.removeAll { $0.id == item.id } }
    }

    func open() {
        if denied {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Reminders")!)
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Reminders.app"))
        }
    }

    private func load() {
        denied = false
        if !watching {
            watching = true
            NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
                MainActor.assumeIsolated { Reminders.shared.load() }
            }
        }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        store.fetchReminders(matching: predicate) { found in
            let list = (found ?? []).map { reminder in
                let parts = reminder.dueDateComponents
                return ReminderItem(id: reminder.calendarItemIdentifier, title: reminder.title ?? "",
                                    due: parts.flatMap { Calendar.current.date(from: $0) }, allDay: parts?.hour == nil,
                                    color: reminder.calendar?.cgColor.map { Color(cgColor: $0) } ?? .gray)
            }
            .sorted { ($0.due ?? .distantFuture, $0.title) < ($1.due ?? .distantFuture, $1.title) }
            Task { @MainActor in
                if list != Reminders.shared.items { Reminders.shared.items = list }
            }
        }
    }

    /// "overdue", "today", "today 14:00", "tomorrow", "Fri 3 Jan"
    static func when(_ item: ReminderItem) -> String? {
        guard let due = item.due else { return nil }
        let calendar = Calendar.current, now = Date()
        if item.allDay ? calendar.startOfDay(for: due) < calendar.startOfDay(for: now) : due < now { return "overdue" }
        if calendar.isDateInToday(due) { return item.allDay ? "today" : due.clock }
        if calendar.isDateInTomorrow(due) { return "tomorrow" }
        return Self.dayFormat.string(from: due)
    }

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "EEE d MMM"
        return f
    }()
}
