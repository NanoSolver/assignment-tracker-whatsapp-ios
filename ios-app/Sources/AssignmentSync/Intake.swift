import SwiftUI
import UniformTypeIdentifiers

struct Intake: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var reference = Date()
    @State private var picking = false
    @State private var consent = false
    @State private var busy = false
    @State private var error: String?
    @State private var drafts: [Draft] = []
    @State private var settings = false
    var accept: ([Assignment]) throws -> Void

    var body: some View {
        NavigationStack {
            Form {
                if drafts.isEmpty {
                    Section {
                        VStack(alignment:.leading,spacing:10) {
                            Label("New assignment",systemImage:"bookmark.fill").font(.caption.bold())
                            Text("Start with a date or a message").font(.system(.title2,design:.rounded,weight:.bold))
                            Text("Check your list before adding it to Calendar and Reminders.").font(.subheadline)
                        }.padding(.vertical,8).foregroundStyle(.white)
                    }.listRowBackground(Color(red:0.024,green:0.30,blue:0.286))
                    Section {
                        Button("Enter a deadline manually", systemImage:"square.and.pencil") { drafts = [Draft()] }
                    } footer: { Text("Manual entry works offline without an API key.") }
                    Section("Import with AI") {
                        Button("Choose a text file", systemImage:"doc") { picking = true }
                        TextEditor(text:$text).frame(minHeight:130).autocorrectionDisabled()
                            .accessibilityLabel("Message excerpt")
                            .overlay(alignment:.topLeading) {
                                if text.isEmpty { Text("Paste a class announcement here…").foregroundStyle(.secondary).padding(.top,8).padding(.leading,5).allowsHitTesting(false) }
                            }
                        Text("\(text.count) / 20,000 characters").foregroundStyle(.secondary)
                        DatePicker("If no timestamp",selection:$reference)
                        Button("Review sharing",systemImage:"arrow.up.circle") { consent = true }
                            .disabled(text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || text.count > 20000)
                        Button("API key & privacy") { settings = true }
                    }
                    Section {
                        Text("Paste messages above or choose an unzipped .txt export without media. Keep only relevant lines. Remove personal details and anything you don’t have permission to share.")
                    }
                } else {
                    Section { Text("Check dates and sources. Saving here only adds items to your list.") }
                    ForEach($drafts) { $draft in
                        Section {
                            Toggle("Include",isOn:$draft.selected)
                            TextField("Title",text:$draft.title)
                            TextField("Course",text:$draft.course)
                            DatePicker("Due",selection:$draft.due)
                            TextField("Notes",text:$draft.notes,axis:.vertical)
                            if !draft.source.isEmpty { Text(draft.source).font(.footnote).foregroundStyle(.secondary) }
                        }
                    }
                    Button("Add selected to Inbox") {
                        do {
                            try accept(drafts.filter(\.selected).map { $0.assignment() })
                            dismiss()
                        } catch { self.error = error.localizedDescription }
                    }.disabled(!drafts.contains(where:\.selected) || drafts.contains { $0.selected && $0.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty })
                    Button("Back to import") { drafts = []; error = nil }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .disabled(busy)
            .overlay { if busy { ProgressView("Finding deadlines…").padding().background(.regularMaterial,in:RoundedRectangle(cornerRadius:16)) } }
            .navigationTitle(drafts.isEmpty ? "Add deadlines" : "Review deadlines")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() }.disabled(busy) }
            .interactiveDismissDisabled(busy)
            .sheet(isPresented:$settings) { PrivacySettings() }
            .alert("Share this text with AI?",isPresented:$consent) {
                Button("Cancel",role:.cancel) {}
                Button("Allow and analyze") { Task { await analyze() } }
            } message: {
                Text("The entire editor text, reference time and time zone will go through OpenRouter to a Gemini provider. Your account may be charged. Only continue if you have permission to share this content. You can edit it first.")
            }
            .fileImporter(isPresented:$picking,allowedContentTypes:[.plainText]) { result in
                do {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let handle = try FileHandle(forReadingFrom:url)
                    defer { try? handle.close() }
                    let bytes = try handle.read(upToCount:2_000_001) ?? Data()
                    guard bytes.count <= 2_000_000, let raw = String(data:bytes,encoding:.utf8) else {
                        error = "Choose a UTF-8 text file under 2 MB or paste an excerpt."
                        return
                    }
                    text = String(raw.suffix(20000))
                    error = raw.count > 20000 ? "Showing only the last 20,000 characters. Paste earlier excerpts separately." : nil
                } catch { self.error = error.localizedDescription }
            }
        }
    }

    private func analyze() async {
        busy = true
        error = nil
        defer { busy = false }
        do {
            drafts = try await PersonalAI.analyze(text,reference:reference)
            if drafts.isEmpty { error = "No clear deadlines found. Try another excerpt or enter one manually." }
        } catch { self.error = error.localizedDescription }
    }
}

struct PrivacySettings: View {
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var saved = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("OpenRouter") {
                    Text(saved ? "Personal key saved on this iPhone" : "No personal key saved")
                    SecureField("Personal API key",text:$key).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button(saved ? "Replace key" : "Save key") { update(key) }.disabled(key.isEmpty)
                    if saved { Button("Delete key",role:.destructive) { update(nil) } }
                    if let message { Text(message) }
                }
                Section("Privacy") {
                    Text("Manual entry stays on this device. Your key is stored in Keychain and sent only to OpenRouter for authorization. It is never sent to the PC.")
                    Text("Each analysis requires confirmation. OpenRouter routes editor text, reference date and time zone to a provider for \(PersonalAI.model). Provider processing and charges depend on your account.")
                    Text("Providers may retain inputs or use them for training under their own policies. No advertising or tracking SDKs are used. Use Delete from list to erase a local deadline after removing its saved event and reminder. Delete key removes the local credential. Contact your provider about data already sent.")
                    Link("Privacy policy",destination:URL(string:"https://github.com/NanoSolver/assignment-tracker-whatsapp-ios/blob/main/PRIVACY.md")!)
                    Link("OpenRouter privacy policy",destination:URL(string:"https://openrouter.ai/privacy")!)
                    Text("Saved deadlines can include source excerpts. Add All writes them to Calendar and Reminders, which may sync through your accounts. Remove saved items before deleting local records to keep control of these copies.")
                }
            }
            .navigationTitle("API key & privacy").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onAppear {
                do { saved = try PersonalAI.read() != nil } catch { message = error.localizedDescription }
            }
        }
    }

    private func update(_ value: String?) {
        do {
            try PersonalAI.save(value)
            saved = value != nil
            key = ""
            message = saved ? "Key saved." : "Key deleted."
        } catch { message = error.localizedDescription }
    }
}
