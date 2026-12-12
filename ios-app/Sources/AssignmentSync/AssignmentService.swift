import Foundation

enum SyncError: LocalizedError {
    #if PC_COMPANION
    case invalidURL
    case server(Int)
    #endif
    case invalidDate
    case missingCalendar
    case missingReminderList

    var errorDescription: String? {
        switch self {
        #if PC_COMPANION
        case .invalidURL: return "Enter your PC address as http://192.168.x.x:3000 (no path)."
        case .server(let code): return "The listener returned HTTP \(code). Check that it is running on your PC."
        #endif
        case .invalidDate: return "This assignment has an invalid due date. Check the date and try again."
        case .missingCalendar: return "No writable calendar is available. Create or enable one in Calendar settings."
        case .missingReminderList: return "No writable Reminders list is available. Create or enable one in Reminders."
        }
    }
}

#if PC_COMPANION
struct AssignmentService {
    let baseURL: URL

    init(address: String) throws {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed),
              components.scheme?.lowercased() == "http",
              let host = components.host, !host.isEmpty,
              components.port != nil,
              components.path.isEmpty || components.path == "/",
              components.query == nil, components.fragment == nil,
              let url = components.url else { throw SyncError.invalidURL }
        baseURL = url
    }

    func fetch() async throws -> [Assignment] {
        let url = baseURL.appendingPathComponent("assignments")
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return try JSONDecoder().decode([Assignment].self, from: data)
    }

    func markSynced(_ id: String, revision: String) async throws {
        let url = baseURL.appendingPathComponent("assignments")
            .appendingPathComponent(id)
            .appendingPathComponent("synced")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(revision, forHTTPHeaderField: "X-Assignment-Revision")
        request.timeoutInterval = 15
        let (_, response) = try await URLSession.shared.data(for: request)
        try check(response)
    }

    private func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw SyncError.server(0) }
        guard (200...299).contains(http.statusCode) else { throw SyncError.server(http.statusCode) }
    }
}
#endif
