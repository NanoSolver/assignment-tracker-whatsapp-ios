import Foundation

enum SyncError: LocalizedError {
    #if PC_COMPANION
    case invalidURL
    case missingToken
    case server(Int)
    #endif
    case invalidDate
    case missingCalendar
    case missingReminderList

    var errorDescription: String? {
        switch self {
        #if PC_COMPANION
        case .invalidURL: return "Enter an HTTPS listener address or a local HTTP address with a port. Omit paths and credentials."
        case .missingToken: return "Save the private access token for this HTTPS listener in Settings."
        case .server(401): return "Listener access denied. Check the access token in Settings."
        case .server(let code): return "The listener returned HTTP \(code). Refresh and check the connection."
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
    var account: String { "listener:" + baseURL.absoluteString }

    init(address: String) throws {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || (scheme == "http" && components.port != nil),
              components.user == nil, components.password == nil,
              let host = components.host, !host.isEmpty,
              components.path.isEmpty || components.path == "/",
              components.query == nil, components.fragment == nil else { throw SyncError.invalidURL }
        components.path = ""
        components.scheme = scheme
        components.host = host.lowercased()
        guard let url = components.url else { throw SyncError.invalidURL }
        baseURL = url
    }

    private func authorized(_ url: URL) throws -> URLRequest {
        var request = URLRequest(url:url)
        if baseURL.scheme == "https" {
            guard let token = try PersonalAI.read(account:account) else { throw SyncError.missingToken }
            request.setValue("Bearer \(token)",forHTTPHeaderField:"Authorization")
        }
        request.timeoutInterval = 15
        return request
    }

    func fetch() async throws -> [Assignment] {
        let url = baseURL.appendingPathComponent("assignments")
        let request = try authorized(url)
        let (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirect())
        try check(response)
        return try JSONDecoder().decode([Assignment].self, from: data)
    }

    func markSynced(_ id: String, revision: String) async throws {
        let url = baseURL.appendingPathComponent("assignments")
            .appendingPathComponent(id)
            .appendingPathComponent("synced")
        var request = try authorized(url)
        request.httpMethod = "POST"
        request.setValue(revision, forHTTPHeaderField: "X-Assignment-Revision")
        request.timeoutInterval = 15
        let (_, response) = try await URLSession.shared.data(for: request, delegate: NoRedirect())
        try check(response)
    }

    private func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw SyncError.server(0) }
        guard (200...299).contains(http.statusCode) else { throw SyncError.server(http.statusCode) }
    }
}
private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
#endif
