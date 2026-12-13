#if SWIFT_PACKAGE
import SharedStorage
#endif
import SwiftUI
import WidgetKit

@MainActor
struct ContentView: View {
    #if PC_COMPANION
    @AppStorage("listenerURL") private var listenerURL = ""
    @State private var accessToken = ""
    @State private var tokenStatus = ""
    #endif
    @State private var local: [Assignment] = []
    @State private var remote: [Assignment] = []
    @State private var importing = false
    @State private var settings = false
    private var assignments: [Assignment] { (local + remote).sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) } }
    @State private var savedItems: [String: SavedItems] = [:]
    @State private var working = false
    @State private var removal: Assignment?
    @State private var statusMessage: String?
    @State private var errorMessage: String?
    private let eventSync = EventSyncService()
    private let storageKey = "savedAssignmentItems"

    @Environment(\.scenePhase) private var phase
    @AppStorage("leadMinutes") private var leadMinutes = 1440
    @AppStorage("completedIDs") private var completedData = Data()
    @State private var selectedDay = Date()
    @State private var planItem: Assignment?
    @State private var sharedText = ""
    private var completed: Set<String> { (try? JSONDecoder().decode(Set<String>.self, from:completedData)) ?? [] }
    private var library: [Assignment] {
        let ids = Set(assignments.map(\.id))
        return assignments + bookmarks.filter { !ids.contains($0.id) }
    }
    @State private var bookmarks: [Assignment] = []
    @State private var tab = 0
    @State private var search = ""
    @State private var filter = Scope.all
    @State private var deleting: Assignment?
    @Environment(\.colorScheme) private var scheme
    private var accent: Color { scheme == .dark ? Color.tangerine : Color(red:0.10,green:0.24,blue:0.48) }
    private var paper: Color { scheme == .dark ? Color(red:0.035,green:0.065,blue:0.13) : Color(red:0.945,green:0.96,blue:0.985) }
    enum Scope: String, CaseIterable { case all = "All deadlines", submitted = "Submitted", today = "Today", week = "Next 7 days", overdue = "Past due", pending = "Ready to add" }

    var body: some View {
        TabView(selection:$tab) {
            planner(saved:false).tabItem { Label("Inbox",systemImage:"tray.full") }.tag(0)
            planner(saved:true).tabItem { Label("Saved",systemImage:"bookmark.fill") }.tag(1)
            calendarTab.tabItem { Label("Calendar",systemImage:"calendar") }.tag(3)
            preferences.tabItem { Label("Settings",systemImage:"gearshape") }.tag(2)
        }
        .tint(accent)
        .sheet(item:$planItem) { StudyPlan(item:$0) }
        .onChange(of:phase) { _,value in if value == .active { checkShared() } }
        .onChange(of:widgetRows) { _,rows in publishWidget(rows) }
        .onChange(of:tab) { _,_ in search = ""; filter = .all }
        .alert("Delete this deadline?",isPresented:Binding(get:{ deleting != nil },set:{ if !$0 { deleting = nil } }),presenting:deleting) { item in
            Button("Delete",role:.destructive) {
                do {
                    if bookmarked(item) { try writeBookmarks(bookmarks.filter { $0.id != item.id }) }
                    try writeLocal(local.filter { $0.id != item.id })
                    completedData = (try? JSONEncoder().encode(completed.subtracting([item.id]))) ?? completedData
                    savedItems[item.id] = nil
                    persistSavedItems()
                } catch { errorMessage = error.localizedDescription }
            }
            Button("Cancel",role:.cancel) {}
        } message: { item in Text("Remove \(item.title) from Inbox and Saved on this iPhone.") }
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
            .sheet(isPresented:$importing,onDismiss:{ sharedText = ""; checkShared() }) { Intake(text:sharedText,accept: importItems) }
            .sheet(isPresented:$settings) { PrivacySettings() }
            .onAppear {
                loadSavedItems()
                checkShared()
                do {
                    let file = try localURL().deletingLastPathComponent().appendingPathComponent("bookmarks.json")
                    if FileManager.default.fileExists(atPath:file.path) {
                        bookmarks = try JSONDecoder().decode([Assignment].self,from:Data(contentsOf:file))
                    }
                    let url = try localURL()
                    if FileManager.default.fileExists(atPath:url.path) {
                        local = try JSONDecoder().decode([Assignment].self,from:Data(contentsOf:url))
                    }
                    publishWidget(widgetRows)
                } catch { errorMessage = error.localizedDescription }
            }
    }

    private func shown(_ saved: Bool) -> [Assignment] {
        let now = Date()
        let end = Calendar.current.date(byAdding:.day,value:7,to:now) ?? now
        return (saved ? bookmarks : assignments).filter { item in
            guard search.isEmpty || [item.title,item.course,item.teacher ?? "",item.notes,item.chat ?? ""].joined(separator:" ").localizedCaseInsensitiveContains(search) else { return false }
            if completed.contains(item.id) && filter != .all && filter != .submitted { return false }
            switch filter {
            case .submitted: return completed.contains(item.id)
            case .all: return true
            case .pending: return needsAdd(item)
            case .today: return item.dueDate.map(Calendar.current.isDateInToday) ?? false
            case .week: return item.dueDate.map { $0 >= now && $0 < end } ?? false
            case .overdue: return item.dueDate.map { $0 < now } ?? false
            }
        }.sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private func planner(saved: Bool) -> some View {
        let items = shown(saved)
        let pending = items.filter(needsAdd)
        return NavigationStack {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:14) {
                    if search.isEmpty && filter == .all {
                        overview(saved ? bookmarks : assignments, saved:saved)
                    }
                    if let errorMessage { Label(errorMessage,systemImage:"exclamationmark.circle").foregroundStyle(.red).font(.callout) }
                    if let statusMessage { Text(statusMessage).font(.callout).foregroundStyle(.secondary) }
                    if working { ProgressView().frame(maxWidth:.infinity) }
                    HStack {
                        Menu {
                            Picker("Show",selection:$filter) {
                                ForEach(Scope.allCases,id:\.self) { option in Text(option.rawValue).tag(option) }
                            }
                        } label: { Label(filter.rawValue,systemImage:"line.3.horizontal.decrease.circle").font(.headline).frame(minHeight:44) }
                        Spacer()
                        Text("\(items.count)").monospacedDigit().foregroundStyle(.secondary)
                    }
                    if items.isEmpty {
                        if !search.isEmpty || filter != .all {
                            ContentUnavailableView("No matches",systemImage:"magnifyingglass",description:Text("Try another course or filter."))
                            Button("Clear filters") { filter = .all; search = "" }.frame(maxWidth:.infinity)
                        } else if saved {
                            ContentUnavailableView("Keep deadlines handy",systemImage:"bookmark",description:Text("Tap a bookmark in Inbox to keep a copy here, even offline."))
                            Button("Go to Inbox") { tab = 0 }.frame(maxWidth:.infinity)
                        } else {
                            ContentUnavailableView("Start your list",systemImage:"text.badge.plus",description:Text("Enter a deadline or import a class announcement."))
                            Button("Add deadlines") { importing = true }.buttonStyle(.borderedProminent).frame(maxWidth:.infinity)
                        }
                    }
                    ForEach(items) { item in assignmentRow(item) }
                }.padding(.horizontal,18).padding(.bottom,24)
            }
            .background(paper.ignoresSafeArea())
            .navigationTitle(saved ? "Saved" : "Inbox")
            .searchable(text:$search,prompt:"Search courses and assignments")
            .toolbar {
                ToolbarItemGroup(placement:.topBarTrailing) {
                    #if PC_COMPANION
                    Button("Sync",systemImage:"arrow.triangle.2.circlepath") {
                        if listenerURL.isEmpty { tab = 2 } else { Task { await refresh() } }
                    }.disabled(working)
                    #endif
                    Menu {
                        Button("Add deadlines",systemImage:"plus") { importing = true }
                        if !saved && items.contains(where: { !bookmarked($0) }) {
                            Button("Save visible assignments",systemImage:"bookmark") { saveVisible(items) }
                        }
                        Button("API key & privacy",systemImage:"lock.shield") { settings = true }
                    } label: { Image(systemName:"ellipsis.circle") }.accessibilityLabel("Assignment menu").disabled(working)
                    Button("Add deadlines",systemImage:"plus.circle.fill") { importing = true }.disabled(working)
                }
            }
            .safeAreaInset(edge:.bottom) {
                if !pending.isEmpty {
                    Button { Task { await addAll(pending) } } label: {
                        HStack {
                            Image(systemName:"calendar.badge.plus")
                            Text("Add All (\(pending.count))").bold()
                            Spacer()
                            Text("Calendar & Reminders").font(.caption)
                        }.padding().foregroundStyle(Color.navy).background(Color.tangerine,in:RoundedRectangle(cornerRadius:17))
                    }.disabled(working).padding(.horizontal,16).padding(.vertical,8).background(.ultraThinMaterial)
                }
            }
        }
    }

    private func overview(_ items: [Assignment], saved: Bool) -> some View {
        let upcoming = items.filter { !completed.contains($0.id) }.compactMap(\.dueDate).filter { $0 >= Date() }.sorted()
        return VStack(alignment:.leading,spacing:12) {
            HStack {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.subheadline.weight(.medium))
                Spacer()
                Image(systemName:saved ? "bookmark.fill" : "calendar").font(.title3)
            }.foregroundStyle(Color.tangerine)
            Text(upcoming.isEmpty ? (items.isEmpty ? (saved ? "Your collection" : "Your study planner") : "Nothing upcoming") : "\(upcoming.count) upcoming")
                .font(.system(.largeTitle,design:.rounded,weight:.bold))
            if let next = upcoming.first {
                Label("Next · " + next.formatted(date:.abbreviated,time:.shortened),systemImage:"clock")
            } else {
                Text(saved ? "Available on this iPhone" : "Bookmark to keep. Add All to schedule.").font(.subheadline)
            }
        }.foregroundStyle(.white).padding(22).frame(maxWidth:.infinity,alignment:.leading)
        .background(alignment:.trailing) {
            Image(systemName:"bookmark.fill").resizable().scaledToFit().foregroundStyle(.white.opacity(0.07)).rotationEffect(.degrees(16)).offset(x:8,y:22)
        }
        .background(Color.navy,in:RoundedRectangle(cornerRadius:24))
        .clipShape(RoundedRectangle(cornerRadius:24))
    }

    private var preferences: some View {
        NavigationStack {
            Form {
                Section("Calendar alerts") {
                    Picker("Before deadline", selection:$leadMinutes) {
                        ForEach([0,15,30,60,180,720,1440,2880],id:\.self) { minutes in
                            Text(minutes == 0 ? "Off" : minutes < 60 ? "\(minutes) minutes" : "\(minutes/60) hours").tag(minutes)
                        }
                    }
                    Text("Applies when Add All creates or updates an event. Calendar controls notification delivery.").font(.footnote)
                }
                Section("Assignment Sync") {
                    Button("API key & privacy",systemImage:"lock.shield") { settings = true }
                    Label("Bookmarks stay on this iPhone. Add All schedules only the pending assignments in your current view.",systemImage:"bookmark").font(.callout)
                }
                #if PC_COMPANION
                Section("PC or private cloud") {
                    TextField("http://192.168.1.42:3000", text:$listenerURL)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().disabled(working)
                        .onChange(of:listenerURL) { _,_ in accessToken = ""; tokenStatus = ""; remote = [] }
                    if listenerURL.lowercased().hasPrefix("https://") {
                        SecureField("Private listener token",text:$accessToken).textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button("Save access token") { storeToken(accessToken) }.disabled(accessToken.isEmpty || working)
                        Button("Forget token for this address",role:.destructive) { storeToken(nil) }.disabled(working)
                        if !tokenStatus.isEmpty { Text(tokenStatus).font(.footnote) }
                    }
                    Button("Sync now",systemImage:"arrow.triangle.2.circlepath") { tab = 0; Task { await refresh() } }.disabled(working || listenerURL.isEmpty)
                    Text("Use your PC address on the same network, or your private HTTPS domain with its own listener token. Never enter an AI key here.").font(.footnote).foregroundStyle(.secondary)
                }
                #endif
            }.navigationTitle("Settings").scrollContentBackground(.hidden).background(paper)
        }
    }

    private func bookmarked(_ item: Assignment) -> Bool { bookmarks.contains { $0.id == item.id } }

    private func writeBookmarks(_ items:[Assignment]) throws {
        let url = try localURL().deletingLastPathComponent().appendingPathComponent("bookmarks.json")
        try JSONEncoder().encode(items).write(to:url,options:[.atomic,.completeFileProtection])
        bookmarks = items
    }

    private func saveVisible(_ items:[Assignment]) {
        do {
            let additions = items.filter { !bookmarked($0) }
            try writeBookmarks(bookmarks + additions)
            statusMessage = "Saved \(additions.count) new assignments."
        } catch { errorMessage = error.localizedDescription }
    }

    private func toggleBookmark(_ item:Assignment) {
        do {
            let removing = bookmarked(item)
            try writeBookmarks(removing ? bookmarks.filter { $0.id != item.id } : bookmarks + [item])
            statusMessage = removing ? "Removed from Saved." : "Saved for offline access."
        } catch { errorMessage = error.localizedDescription }
    }

    private func updateBookmarks(_ incoming:[Assignment]) throws {
        guard !bookmarks.isEmpty else { return }
        let latest = Dictionary(incoming.map { ($0.id,$0) },uniquingKeysWith:{ _,new in new })
        try writeBookmarks(bookmarks.map { latest[$0.id] ?? $0 })
    }

    @ViewBuilder
    private func assignmentRow(_ assignment: Assignment) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment:.center) {
                Text(assignment.course.uppercased()).font(.caption.bold()).tracking(0.8)
                    .foregroundStyle(accent).padding(.vertical,6).padding(.horizontal,10).background(accent.opacity(0.1),in:Capsule())
                Spacer()
                Button { toggleBookmark(assignment) } label: {
                    Image(systemName:bookmarked(assignment) ? "bookmark.fill" : "bookmark")
                        .font(.title3).foregroundStyle(bookmarked(assignment) ? Color.tangerine : accent).frame(width:44,height:44)
                }.accessibilityLabel(bookmarked(assignment) ? "Remove from Saved" : "Save assignment").disabled(working)
            }
            let done = completed.contains(assignment.id)
            Text(assignment.title).font(.system(.title3,design:.rounded,weight:.bold)).strikethrough(done)
            HStack {
                Button(done ? "Submitted" : "Mark submitted",systemImage:done ? "checkmark.circle.fill" : "circle") {
                    var ids = completed
                    if done { ids.remove(assignment.id) } else { ids.insert(assignment.id) }
                    completedData = (try? JSONEncoder().encode(ids)) ?? completedData
                }.disabled(working)
                Spacer()
                if !done, let due = assignment.dueDate, due > Date() {
                    Button("Study plan",systemImage:"sparkles") { planItem = assignment }.disabled(working)
                }
            }.font(.subheadline.weight(.medium)).buttonStyle(.borderless).frame(minHeight:44)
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
                Label((due < Date() ? "Past due · " : "") + due.formatted(date: .abbreviated, time: .shortened), systemImage: "clock")
                    .font(.subheadline.weight(.medium)).foregroundStyle(due < Date() ? Color.red : accent)
            } else {
                Label("Invalid due date", systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(.red)
            }
            if !assignment.notes.isEmpty {
                Text(assignment.notes).font(.subheadline).foregroundStyle(.secondary)
            }
            if done {
                Text("Submitted in Assignment Sync").font(.caption).foregroundStyle(.secondary)
            } else if savedItems[assignment.id]?.excluded == true {
                Text(savedItems[assignment.id]?.eventID == nil ? "Removed · Skipped by Add All" : "Calendar only · Skipped by Add All")
                    .font(.caption)
                Button("Include in Next Add All") {
                    savedItems[assignment.id]?.excluded = false
                    persistSavedItems()
                }
                .buttonStyle(.borderless).disabled(working)
            } else if !needsAdd(assignment) && assignment.synced {
                Label("Synced", systemImage: "checkmark.circle.fill").foregroundStyle(accent)
            } else if assignment.dueDate != nil {
                Text("Ready to add").font(.caption).foregroundStyle(.secondary)
            }
            if let saved = savedItems[assignment.id], saved.eventID != nil || saved.reminderID != nil {
                Button("Remove…", role: .destructive) { removal = assignment }
                    .buttonStyle(.borderless).disabled(working)
            } else if assignment.groupJid == "local" {
                Button("Delete from list",role:.destructive) { deleting = assignment }.disabled(working)
            }
        }
        .padding(18).frame(maxWidth:.infinity,alignment:.leading)
        .background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:20))
        .overlay(RoundedRectangle(cornerRadius:20).stroke(.primary.opacity(0.06)))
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
        tab = 0
        filter = .all
        search = ""
        statusMessage = "Added \(additions.count) to your list. Skipped \(items.count - additions.count) duplicates."
        errorMessage = nil
    }

    #if PC_COMPANION
    private func storeToken(_ value:String?) {
        do {
            let service = try AssignmentService(address:listenerURL)
            guard service.baseURL.scheme == "https" else { throw SyncError.invalidURL }
            try PersonalAI.save(value,account:service.account)
            tokenStatus = value == nil ? "Token removed." : "Saved to Keychain for this address."
            accessToken = ""
        } catch { tokenStatus = error.localizedDescription }
    }

    private func refresh() async {
        working = true
        errorMessage = nil
        statusMessage = nil
        defer { working = false }
        do {
            remote = try await AssignmentService(address: listenerURL).fetch()
            try updateBookmarks(remote)
            statusMessage = "Loaded \(assignments.count) assignment\(assignments.count == 1 ? "" : "s")."
        } catch {
            errorMessage = readable(error)
        }
    }

    #endif

    private func needsAdd(_ assignment: Assignment) -> Bool {
        let saved = savedItems[assignment.id]
        return !completed.contains(assignment.id) && assignment.dueDate != nil && saved?.excluded != true &&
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

    private func addAll(_ batch: [Assignment]) async {
        guard !working else { return }
        working = true
        errorMessage = nil
        statusMessage = nil
        defer { working = false }
        var count = 0
        var failures: [String] = []
        do { try await eventSync.prepareToAdd() }
        catch { errorMessage = readable(error); return }
        for assignment in batch where needsAdd(assignment) {
            do {
                try await addAndAcknowledge(assignment)
                count += 1
            } catch {
                failures.append("\(assignment.title): \(readable(error))")
            }
        }
        #if PC_COMPANION
        if !remote.isEmpty {
            do {
                remote = try await AssignmentService(address: listenerURL).fetch()
                try updateBookmarks(remote)
            }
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
            saved.eventID = try await eventSync.saveEvent(assignment, existing: saved.eventID, leadMinutes:leadMinutes, previousLead:saved.leadMinutes ?? 1440)
            saved.leadMinutes = leadMinutes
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
                try updateBookmarks(updated)
            }
            return
        }
        #if PC_COMPANION
        do {
            try await AssignmentService(address: listenerURL).markSynced(assignment.id, revision: revision)
        } catch {
            throw AcknowledgmentError(detail:readable(error))
        }
        var acknowledged = assignment
        acknowledged.synced = true
        try updateBookmarks([acknowledged])
        #endif
    }

    private func loadSavedItems() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([String: SavedItems].self, from: data) else { return }
        savedItems = decoded
    }

    private struct AcknowledgmentError: LocalizedError {
        let detail: String
        var errorDescription: String? {
            "Saved to Calendar and Reminders. Reconnect and sync, then retry Add All to confirm with the PC. \(detail)"
        }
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
                return "Can't reach the listener. Check the address, network and server."
            default: return urlError.localizedDescription
            }
        }
        #endif
        return error.localizedDescription
    }
}

extension ContentView {
    private var calendarTab: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment:.leading,spacing:14) {
                    DatePicker("Deadline date",selection:$selectedDay,displayedComponents:.date)
                        .datePickerStyle(.graphical).padding(10)
                        .background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:20))
                    let days = Set(library.compactMap(\.dueDate).filter { Calendar.current.isDate($0,equalTo:selectedDay,toGranularity:.month) }.map { Calendar.current.startOfDay(for:$0) }).sorted()
                    if !days.isEmpty {
                        Text("Deadline days").font(.headline)
                        ScrollView(.horizontal,showsIndicators:false) {
                            HStack {
                                ForEach(days,id:\.self) { day in
                                    Button(day.formatted(.dateTime.weekday().day())) { selectedDay = day }
                                        .buttonStyle(.borderedProminent).tint(Calendar.current.isDate(day,inSameDayAs:selectedDay) ? Color.tangerine : Color.navy)
                                        .foregroundStyle(Calendar.current.isDate(day,inSameDayAs:selectedDay) ? Color.navy : .white)
                                }
                            }
                        }
                    }
                    Text(selectedDay.formatted(date:.long,time:.omitted)).font(.title3.bold())
                    let matches = library.filter { item in item.dueDate.map { Calendar.current.isDate($0,inSameDayAs:selectedDay) } ?? false }.sorted { $0.dueDateISO < $1.dueDateISO }
                    if matches.isEmpty { Text("No deadlines on this day.").foregroundStyle(.secondary) }
                    ForEach(matches) { item in assignmentRow(item) }
                    if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
                }.padding()
            }.background(paper).navigationTitle("Calendar")
        }
    }

    private var widgetRows: [String] {
        library.filter { !completed.contains($0.id) && $0.dueDate != nil }
            .sorted { ($0.dueDate ?? .distantPast) < ($1.dueDate ?? .distantPast) }
            .filter { ($0.dueDate ?? .distantPast) > Date() }.prefix(12)
            .flatMap { [$0.title,$0.course,$0.dueDate!.ISO8601Format()] }
    }

    private func publishWidget(_ rows:[String]) {
        guard let folder = SharedStorage.folder else { return }
        do {
            try JSONEncoder().encode(rows).write(to:folder.appendingPathComponent("next.json"),options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
            WidgetCenter.shared.reloadTimelines(ofKind:"AssignmentNext")
        } catch { errorMessage = error.localizedDescription }
    }

    private func checkShared() {
        guard !importing, !working, !settings, planItem == nil,
              let folder = SharedStorage.folder else { return }
        do {
            let urls = try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
            guard let file = urls.first(where:{ $0.lastPathComponent.hasPrefix("inbox-") && $0.pathExtension == "txt" }) else { return }
            let value = try String(contentsOf:file,encoding:.utf8)
            try FileManager.default.removeItem(at:file)
            sharedText = value
            importing = true
        } catch { errorMessage = error.localizedDescription }
    }
}

extension Color {
    static let navy = Color(red:0.063,green:0.145,blue:0.29)
    static let tangerine = Color(red:1,green:0.47,blue:0.16)
}
