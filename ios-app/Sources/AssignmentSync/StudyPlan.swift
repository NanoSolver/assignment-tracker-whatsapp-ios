import SwiftUI

struct StudyPlan: View {
    let item: Assignment
    @Environment(\.dismiss) private var dismiss
    @State private var result = ""
    @State private var error: String?
    @State private var working = false
    @State private var settings = false

    var body: some View {
        NavigationStack {
            List {
                Section(item.course) {
                    Text(item.title).font(.title2.bold())
                    if let date = item.dueDate { Text(date.formatted()) }
                }
                if !result.isEmpty {
                    Section("Suggested sessions") { Text(result).textSelection(.enabled) }
                } else {
                    Section {
                        Text("Allow OpenRouter and its Gemini provider to use the title, course, deadline, current time and time zone to plan study sessions? Your personal account may be charged. No events will be created.")
                        if working { ProgressView() }
                        else {
                            Button("Allow and generate") {
                                Task {
                                    working = true
                                    error = nil
                                    defer { working = false }
                                    do {
                                        result = try await PersonalAI.plan(item)
                                        UserDefaults.standard.set(result,forKey:cacheKey)
                                    } catch { self.error = error.localizedDescription }
                                }
                            }
                            Button("API key & privacy") { settings = true }
                        }
                        if let error { Text(error).foregroundStyle(.red) }
                    }
                }
                if !result.isEmpty {
                    Button("Delete study plan",role:.destructive) {
                        UserDefaults.standard.removeObject(forKey:cacheKey)
                        result = ""
                    }
                }
            }.navigationTitle("Study plan").toolbar { Button("Done") { dismiss() } }
            .sheet(isPresented:$settings) { PrivacySettings() }
            .onAppear { result = UserDefaults.standard.string(forKey:cacheKey) ?? "" }
        }
    }
    private var cacheKey:String { "plan."+item.id+"."+item.dueDateISO }
}
