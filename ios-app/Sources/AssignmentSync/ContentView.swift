import SwiftUI

@MainActor
struct ContentView: View {
    #if PC_COMPANION
    @AppStorage("listenerURL") private var listenerURL = ""
    #endif
    @State private var local: [Assignment] = []
    @State private var remote: [Assignment] = []
    @State private var importing = false
    @State private var settings = false
    @AppStorage("introSeen") private var introSeen = false
    private var assignments: [Assignment] { (local + remote).sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) } }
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
                if !introSeen {
                    Section("Get started") {
                        Text("Enter a deadline offline or review a chat excerpt with your own AI key. Check the results, then use Add All to create calendar events and reminders.")
                        Button("Got it") { introSeen = true }
                    }
                }
                Section {
                    Button("Add deadlines", systemImage:"plus.circle.fill") { importing = true }.disabled(working)
                    Button("API key & privacy", systemImage:"lock.shield") { settings = true }
                }
                #if PC_COMPANION
                Section("PC listener") {
                    TextField("http://192.168.1.42:3000", text: $listenerURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .disabled(working)
                    Button("Sync") { Task { await refresh() } }
                        .disabled(working)
                    Text("Keep your iPhone and PC on the same Wi-Fi. Start the listener before syncing.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                #endif

                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
                if let statusMessage {
                    Section { Text(statusMessage).foregroundStyle(.secondary) }
                }

                Section {
                    if assignments.isEmpty {
                        ContentUnavailableView("No deadlines yet", systemImage: "calendar.badge.clock", description: Text("Tap Add deadlines to enter one or import text."))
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
            .sheet(isPresented:$importing) { Intake(accept: importItems) }
            .sheet(isPresented:$settings) { PrivacySettings() }
            .onAppear {
                loadSavedItems()
                do {
                    let url = try localURL()
                    if FileManager.default.fileExists(atPath:url.path) {
                        local = try JSONDecoder().decode([Assignment].self,from:Data(contentsOf:url))
                    }
                } catch { errorMessage = error.localizedDescription }
            }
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
            } else if assignment.groupJid == "local" {
                Button("Delete from list",role:.destructive) {
                    do {
                        try writeLocal(local.filter { $0.id != assignment.id })
                        savedItems[assignment.id] = nil
                        persistSavedItems()
                    } catch { errorMessage = error.localizedDescription }
                }.buttonStyle(.borderless).disabled(working)
            }
        }
        .padding(.vertical, 4)
    }

    private func localURL() throws -> URL {
        let folder = try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
        return folder.appendingPathComponent("deadlines.json")
    }

    private func writeLocal(_ items: [Assignment]) throws {
        try JSONEncoder().encode(items).write(to:localURL(),options:[.atomic,.completeFileProtection])
        local = items
    }

    private func importItems(_ items: [Assignment]) throws {
        var ids = Set(local.map(\.id))
        let additions = items.filter { ids.insert($0.id).inserted }
        try writeLocal(local + additions)
        statusMessage = "Added \(additions.count) to your list. Skipped \(items.count - additions.count) duplicates."
        errorMessage = nil
    }

    #if PC_COMPANION
    private func refresh() async {
        working = true
        errorMessage = nil
        statusMessage = nil
        defer { working = false }
        do {
            remote = try await AssignmentService(address: listenerURL).fetch()
            statusMessage = "Loaded \(assignments.count) assignment\(assignments.count == 1 ? "" : "s")."
        } catch {
            errorMessage = readable(error)
        }
    }

    #endif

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
        #if PC_COMPANION
        if !remote.isEmpty {
            do { remote = try await AssignmentService(address: listenerURL).fetch() }
            catch { failures.append("Refresh: \(readable(error))") }
        }
        #endif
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
        if assignment.groupJid == "local" {
            var updated = local
            if let index = updated.firstIndex(where: { $0.id == assignment.id }) {
                updated[index].synced = true
                try writeLocal(updated)
            }
            return
        }
        #if PC_COMPANION
        try await AssignmentService(address: listenerURL).markSynced(assignment.id, revision: revision)
        #endif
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
        #if PC_COMPANION
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .cannotConnectToHost, .timedOut, .cannotFindHost:
                return "Can't reach the PC listener. Check the IP address, Wi-Fi, firewall, and that Node is running."
            default: return urlError.localizedDescription
            }
        }
        #endif
        return error.localizedDescription
    }
}
