import Foundation

struct DeadlineChange: Codable, Identifiable {
    let id, at, by, due, text: String
    func local(_ value: String) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value)?.formatted() ?? value
    }
}

struct Assignment: Codable, Identifiable {
    let id: String
    let title: String
    let course: String
    let dueDateISO: String
    let notes: String
    let messageTimestamp: String
    let originalMessage: String
    let groupJid: String
    var synced: Bool
    let chat: String?
    let teacher: String?
    let history: [DeadlineChange]?

    var calendarNotes: String {
        guard !originalMessage.isEmpty else { return notes }
        let label = groupJid == "local" ? "Source" : "WhatsApp (\(messageTimestamp))"
        return [notes, "\(label)\n\(originalMessage)"].filter { !$0.isEmpty }.joined(separator:"\n\n")
    }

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
    var leadMinutes: Int?
    var excluded: Bool?
    var eventRevision: String?
    var reminderRevision: String?
    var eventID: String? = nil
    var reminderID: String? = nil

    var complete: Bool { eventID != nil && reminderID != nil }
}
