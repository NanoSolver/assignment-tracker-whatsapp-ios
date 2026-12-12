import SwiftUI

@MainActor
struct ContentView: View {
    @AppStorage("listenerURL") private var listenerURL = ""
    @State private var assignments: [Assignment] = []
    @State private var savedItems: [String: SavedItems] = [:]
    @State private var working = false
    @State private var removal: Assignment?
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
                        if assignments.contains(where: needsAdd) {
                            Button("Add All") { Task { await addAll() } }
                                .disabled(working)
                        }
                    }
                }
            }
            .navigationTitle("Assignment Sync")
            .confirmationDialog("Remove saved items?", isPresented: Binding(
                get: { removal != nil }, set: { if !$0 { removal = nil } }
            ), presenting: removal) { item in
                if savedItems[item.id]?.reminderID != nil {
                    Button("Remove Reminder Only", role: .destructive) {
                        Task { await remove(item, includingEvent: false) }
                    }
                }
                if savedItems[item.id]?.eventID != nil {
                    Button(savedItems[item.id]?.reminderID == nil ? "Remove Calendar Event" : "Remove Event and Reminder", role: .destructive) {
                        Task { await remove(item, includingEvent: true) }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: { item in
                Text("\(item.title) will stay in Assignment Sync and be skipped by Add All until you include it again.")
            }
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
            if savedItems[assignment.id]?.excluded == true {
                Text(savedItems[assignment.id]?.eventID == nil ? "Removed · Skipped by Add All" : "Calendar only · Skipped by Add All")
                    .font(.caption)
                Button("Include in Next Add All") {
                    savedItems[assignment.id]?.excluded = false
                    persistSavedItems()
                }
                .buttonStyle(.borderless).disabled(working)
            } else if !needsAdd(assignment) && assignment.synced {
                Label("Synced", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else if assignment.dueDate != nil {
                Text("Pending · Tap Add All to save to Calendar and Reminders").font(.caption)
            }
            if let saved = savedItems[assignment.id], saved.eventID != nil || saved.reminderID != nil {
                Button("Remove…", role: .destructive) { removal = assignment }
                    .buttonStyle(.borderless).disabled(working)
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

    private func needsAdd(_ assignment: Assignment) -> Bool {
        let saved = savedItems[assignment.id]
        return assignment.dueDate != nil && saved?.excluded != true &&
            (!assignment.synced || saved?.complete == false)
    }

    private func remove(_ assignment: Assignment, includingEvent: Bool) async {
        guard !working, var saved = savedItems[assignment.id] else { return }
        working = true
        errorMessage = nil
        statusMessage = nil
        defer { working = false }
        do {
            try await eventSync.remove(saved, includingEvent: includingEvent)
            saved.reminderID = nil
            saved.reminderRevision = nil
            if includingEvent {
                saved.eventID = nil
                saved.eventRevision = nil
            }
            saved.excluded = true
            savedItems[assignment.id] = saved
            persistSavedItems()
            statusMessage = "Removed. Add All will skip this assignment."
        } catch {
            errorMessage = readable(error)
        }
    }

    private func addAll() async {
        guard !working else { return }
        working = true
        errorMessage = nil
        statusMessage = nil
        defer { working = false }
        var count = 0
        var failures: [String] = []
        do { try await eventSync.prepareToAdd() }
        catch { errorMessage = readable(error); return }
        for assignment in assignments where needsAdd(assignment) {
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
