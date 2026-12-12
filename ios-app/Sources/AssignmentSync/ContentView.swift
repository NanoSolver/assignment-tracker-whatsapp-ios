import SwiftUI

@MainActor
struct ContentView: View {
    @AppStorage("listenerURL") private var listenerURL = ""
    @State private var assignments: [Assignment] = []
    @State private var savedItems: [String: SavedItems] = [:]
    @State private var working = false
    @State private var statusMessage: String?
    @State private var errorMessage: String?
    private let eventSync = EventSyncService()
    private let storageKey = "savedAssignmentItems"

    var body: some View {
        NavigationStack {
            Form {
                Section("PC listener") {
                    TextField("http://192.168.1.42:3000", text: $listenerURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    Button("Sync") { Task { await refresh() } }
                        .disabled(working)
                    Text("Keep your iPhone and PC on the same Wi-Fi. Start the listener before syncing.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
                if let statusMessage {
                    Section { Text(statusMessage).foregroundStyle(.secondary) }
                }

                Section {
                    if assignments.isEmpty {
                        ContentUnavailableView("No assignments loaded", systemImage: "calendar.badge.clock", description: Text("Enter your PC address and tap Sync."))
                    } else {
                        ForEach(assignments) { assignment in
                            assignmentRow(assignment)
                        }
                    }
                } header: {
                    HStack {
                        Text("Assignments")
                        Spacer()
                        if assignments.contains(where: { !$0.synced }) {
                            Button("Add All") { Task { await addAll() } }
                                .disabled(working)
                        }
                    }
                }
            }
            .navigationTitle("Assignment Sync")
            .onAppear { loadSavedItems() }
        }
    }

    @ViewBuilder
    private func assignmentRow(_ assignment: Assignment) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(assignment.course).font(.caption.weight(.semibold)).foregroundStyle(.tint)
            Text(assignment.title).font(.headline)
            if let chat = assignment.chat { Text(chat).font(.caption) }
            if let changes = assignment.history, let first = changes.first {
                Text(assignment.teacher.map { "Teacher · \($0)" } ?? "Unconfirmed sender · \(first.by)")
                DisclosureGroup(changes.count > 1 ? "Deadline history" : "Original announcement") {
                    ForEach(changes) { change in
                        VStack(alignment: .leading) {
                            Text("\(change.by) · \(change.local(change.at))").font(.caption)
                            Text("Due \(change.local(change.due))").bold()
                            Text(change.text).font(.footnote)
                        }
                    }
                }
            }
            if let due = assignment.dueDate {
                Label(due.formatted(date: .abbreviated, time: .shortened), systemImage: "clock")
                    .font(.subheadline)
            } else {
                Label("Invalid due date", systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(.red)
            }
            if !assignment.notes.isEmpty {
                Text(assignment.notes).font(.subheadline).foregroundStyle(.secondary)
            }
            if assignment.synced {
                Label("Synced", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button(savedItems[assignment.id]?.complete == true ? "Update Calendar & Reminders" : "Add to Calendar & Reminders") {
                    Task { await add(assignment) }
                }
                .disabled(working || assignment.dueDate == nil)
            }
        }
        .padding(.vertical, 4)
    }

    private func refresh() async {
        working = true
        errorMessage = nil
        statusMessage = nil
        defer { working = false }
        do {
            assignments = try await AssignmentService(address: listenerURL).fetch()
            statusMessage = "Loaded \(assignments.count) assignment\(assignments.count == 1 ? "" : "s")."
        } catch {
            errorMessage = readable(error)
        }
    }

    private func add(_ assignment: Assignment) async {
        working = true
        errorMessage = nil
        statusMessage = nil
        defer { working = false }
        do {
            try await addAndAcknowledge(assignment)
            assignments = try await AssignmentService(address: listenerURL).fetch()
            statusMessage = "Saved to Calendar and Reminders."
        } catch {
            errorMessage = readable(error)
        }
    }

    private func addAll() async {
        working = true
        errorMessage = nil
        statusMessage = nil
        defer { working = false }
        var count = 0
        var failures: [String] = []
        for assignment in assignments where !assignment.synced {
            do {
                try await addAndAcknowledge(assignment)
                count += 1
            } catch {
                failures.append("\(assignment.title): \(readable(error))")
            }
        }
        do { assignments = try await AssignmentService(address: listenerURL).fetch() }
        catch { failures.append("Refresh: \(readable(error))") }
        statusMessage = "Synced \(count) assignment\(count == 1 ? "" : "s")."
        if !failures.isEmpty { errorMessage = failures.joined(separator: "\n") }
    }

    private func addAndAcknowledge(_ assignment: Assignment) async throws {
        var saved = savedItems[assignment.id] ?? SavedItems()
        let revision = assignment.history?.last?.id ?? assignment.messageTimestamp
        if saved.eventID == nil || saved.eventRevision != revision {
            saved.eventID = try await eventSync.saveEvent(assignment, existing: saved.eventID)
            saved.eventRevision = revision
            savedItems[assignment.id] = saved
            persistSavedItems()
        }
        if saved.reminderID == nil || saved.reminderRevision != revision {
            saved.reminderID = try await eventSync.saveReminder(assignment, existing: saved.reminderID)
            saved.reminderRevision = revision
            savedItems[assignment.id] = saved
            persistSavedItems()
        }
        try await AssignmentService(address: listenerURL).markSynced(assignment.id, revision: revision)
    }

    private func loadSavedItems() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: SavedItems].self, from: data) else { return }
        savedItems = decoded
    }

    private func persistSavedItems() {
        guard let data = try? JSONEncoder().encode(savedItems) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }

    private func readable(_ error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .cannotConnectToHost, .timedOut, .cannotFindHost:
                return "Can't reach the PC listener. Check the IP address, Wi-Fi, firewall, and that Node is running."
            default: return urlError.localizedDescription
            }
        }
        return error.localizedDescription
    }
}
