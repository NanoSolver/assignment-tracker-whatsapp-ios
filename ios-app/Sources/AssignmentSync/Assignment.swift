import Foundation

struct Assignment: Codable, Identifiable {
    let id: String
    let title: String
    let course: String
    let dueDateISO: String
    let notes: String
    let messageTimestamp: String
    let originalMessage: String
    let groupJid: String
    let synced: Bool

    var dueDate: Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: dueDateISO) { return date }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: dueDateISO)
    }
}

struct SavedItems: Codable {
    var eventID: String? = nil
    var reminderID: String? = nil

    var complete: Bool { eventID != nil && reminderID != nil }
}
