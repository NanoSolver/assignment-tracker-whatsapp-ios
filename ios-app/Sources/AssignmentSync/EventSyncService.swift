import EventKit
import Foundation

@MainActor
final class EventSyncService {
    private let store = EKEventStore()

    func saveEvent(_ assignment: Assignment) async throws -> String {
        guard let dueDate = assignment.dueDate else { throw SyncError.invalidDate }
        let allowed = try await store.requestFullAccessToEvents()
        guard allowed else { throw PermissionError.calendar }
        guard let calendar = store.defaultCalendarForNewEvents else { throw SyncError.missingCalendar }
        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = "\(assignment.course): \(assignment.title)"
        event.startDate = dueDate.addingTimeInterval(-3600)
        event.endDate = dueDate
        event.notes = "\(assignment.notes)\n\nOriginal WhatsApp message (\(assignment.messageTimestamp)):\n\(assignment.originalMessage)"
        event.addAlarm(EKAlarm(absoluteDate: dueDate.addingTimeInterval(-24 * 3600)))
        try store.save(event, span: .thisEvent)
        return event.eventIdentifier
    }

    func saveReminder(_ assignment: Assignment) async throws -> String {
        guard let dueDate = assignment.dueDate else { throw SyncError.invalidDate }
        let allowed = try await store.requestFullAccessToReminders()
        guard allowed else { throw PermissionError.reminders }
        guard let calendar = store.defaultCalendarForNewReminders() else { throw SyncError.missingReminderList }
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = calendar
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
