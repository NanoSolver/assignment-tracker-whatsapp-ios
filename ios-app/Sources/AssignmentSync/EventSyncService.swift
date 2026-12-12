import EventKit
import Foundation

@MainActor
final class EventSyncService {
    private let store = EKEventStore()

    func prepareToAdd() async throws {
        guard try await store.requestFullAccessToEvents() else { throw PermissionError.calendar }
        guard try await store.requestFullAccessToReminders() else { throw PermissionError.reminders }
        guard store.defaultCalendarForNewEvents != nil else { throw SyncError.missingCalendar }
        guard store.defaultCalendarForNewReminders() != nil else { throw SyncError.missingReminderList }
    }

    func remove(_ saved: SavedItems, includingEvent: Bool) async throws {
        if saved.reminderID != nil {
            guard try await store.requestFullAccessToReminders() else { throw PermissionError.reminders }
        }
        if includingEvent && saved.eventID != nil {
            guard try await store.requestFullAccessToEvents() else { throw PermissionError.calendar }
        }
        do {
            if let id = saved.reminderID, let reminder = store.calendarItem(withIdentifier: id) as? EKReminder {
                try store.remove(reminder, commit: false)
            }
            if includingEvent, let id = saved.eventID, let event = store.event(withIdentifier: id) {
                try store.remove(event, span: .thisEvent, commit: false)
            }
            try store.commit()
        } catch {
            store.reset()
            throw error
        }
    }

    func saveEvent(_ assignment: Assignment, existing: String?) async throws -> String {
        guard let dueDate = assignment.dueDate else { throw SyncError.invalidDate }
        guard let calendar = store.defaultCalendarForNewEvents else { throw SyncError.missingCalendar }
        let event = existing.flatMap { store.event(withIdentifier: $0) } ?? EKEvent(eventStore: store)
        if event.calendar == nil { event.calendar = calendar }
        if let previousDue = event.endDate {
            for alarm in event.alarms ?? [] where alarm.absoluteDate == previousDue.addingTimeInterval(-86400) {
                event.removeAlarm(alarm)
            }
        }
        event.title = "\(assignment.course): \(assignment.title)"
        event.startDate = dueDate.addingTimeInterval(-3600)
        event.endDate = dueDate
        event.notes = "\(assignment.notes)\n\nOriginal WhatsApp message (\(assignment.messageTimestamp)):\n\(assignment.originalMessage)"
        event.addAlarm(EKAlarm(absoluteDate: dueDate.addingTimeInterval(-24 * 3600)))
        try store.save(event, span: .thisEvent)
        return event.eventIdentifier
    }

    func saveReminder(_ assignment: Assignment, existing: String?) async throws -> String {
        guard let dueDate = assignment.dueDate else { throw SyncError.invalidDate }
        guard let calendar = store.defaultCalendarForNewReminders() else { throw SyncError.missingReminderList }
        let reminder = existing.flatMap { store.calendarItem(withIdentifier: $0) as? EKReminder } ?? EKReminder(eventStore: store)
        if reminder.calendar == nil { reminder.calendar = calendar }
        reminder.title = "\(assignment.course): \(assignment.title)"
        reminder.notes = "\(assignment.notes)\n\nOriginal WhatsApp message:\n\(assignment.originalMessage)"
        var components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: dueDate)
        components.timeZone = .current
        reminder.startDateComponents = components
        reminder.dueDateComponents = components
        try store.save(reminder, commit: true)
        return reminder.calendarItemIdentifier
    }

    enum PermissionError: LocalizedError {
        case calendar
        case reminders

        var errorDescription: String? {
            switch self {
            case .calendar: return "Calendar access was denied. Enable full access in Settings → Privacy & Security → Calendars."
            case .reminders: return "Reminders access was denied. Enable full access in Settings → Privacy & Security → Reminders."
            }
        }
    }
}
