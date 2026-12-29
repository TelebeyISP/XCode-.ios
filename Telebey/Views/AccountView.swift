import SwiftUI

struct AccountView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @State private var phone = ""
    @State private var alerts = true
    @State private var saved = false
    @State private var signingOut = false

    var body: some View {
        NavigationStack {
            Page(L("Account")) {
                if let profile = store.profile, store.hasAccount {
                    member(profile)
                } else {
                    SignInPrompt(text: L("Your details, messages to support and settings are here."))
                }
                Section {
                    RowLink(L("Help center"), "questionmark.circle") { HelpView() }
                    RowLink(L("Settings"), "gearshape") { SettingsView() }
                }
                Section {
                    link(L("Telebey website"), "safari") { store.api.page("") }
                    link(L("Privacy Policy"), "hand.raised") { store.api.page("privacy") }
                    link(L("Terms of Use"), "doc.text") { store.api.page("terms") }
                }
                if store.hasAccount { leaving }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Close")) { dismiss() } } }
            .onAppear(perform: fill)
            .onChange(of: store.profile) { fill() }
        }
    }

    private func fill() {
        phone = store.profile?.phone ?? ""
        alerts = store.profile?.billingAlerts ?? true
    }

    @ViewBuilder private func member(_ profile: Profile) -> some View {
        Section {
            HStack(spacing: 14) {
                PhotoMenu()
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.displayName).font(.title3.bold())
                    Text(profile.email).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        Section {
            RowLink(store.unread > 0 ? L("Notifications ({n} new)", ["n": String(store.unread)]) : L("Notifications"), "bell") { NoticesView() }
            RowLink(L("Data use"), "chart.bar") { UsageView(lineId: "") }
            RowLink(L("Message support"), "bubble.left") { SupportView() }
        }
        Section(L("Contact phone")) {
            TextField(L("Phone number"), text: $phone).keyboardType(.phonePad).textContentType(.telephoneNumber).environment(\.layoutDirection, .leftToRight)
            Toggle(L("Tell me about bills and data use"), isOn: $alerts)
            WorkButton(saved ? L("Saved") : L("Save"), look: .row) {
                try await store.save(phone: phone, billingAlerts: alerts)
                saved = true
            }
        }
    }

    private var leaving: some View {
        Section {
            Button(L("Sign out")) { signingOut = true }
                .confirmationDialog(L("Sign out of Telebey?"), isPresented: $signingOut, titleVisibility: .visible) {
                    Button(L("Sign out"), role: .destructive) { Task { await store.signOut() } }
                    Button(L("Stay signed in"), role: .cancel) {}
                }
            NavigationLink { DeleteAccountView() } label: { Text(L("Delete my account")).foregroundStyle(.red) }
        }
    }

    private func link(_ title: String, _ icon: String, _ url: @escaping () -> URL?) -> some View {
        Button { if let url = url() { openURL(url) } } label: { RowLabel(title, icon) }
    }
}

struct SupportView: View {
    @Environment(Store.self) private var store
    @State private var subject: String
    @State private var message = ""
    @State private var sent = false
    @State private var messages: [SupportMessage] = []

    init(subject: String = "") { _subject = State(initialValue: subject) }

    var body: some View {
        Page(L("Support")) {
            if !store.hasAccount {
                SignInPrompt(text: L("Sign in, so support knows who you are and can answer."))
            } else {
                Section {
                    TextField(L("Subject"), text: $subject)
                    TextField(L("Message"), text: $message, axis: .vertical).lineLimit(4...10)
                    WorkButton(L("Send message"), look: .row) {
                        try await store.sendMessage(subject: subject, message: message)
                        subject = ""
                        message = ""
                        sent = true
                        await load()
                    }
                    .disabled(subject.isEmpty || message.isEmpty)
                } footer: {
                    if sent { Text(verbatim: "\(L("Your message is with support.")) \(L("You can follow it below."))") }
                }
            }
            if !messages.isEmpty {
                Section(L("Your messages")) {
                    ForEach(messages) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.subject).font(.headline)
                            Text(item.message).font(.subheadline)
                            Text(verbatim: item.statusText + Format.comma + Format.date(item.createdAt)).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .task(id: store.hasAccount) { await load() }
    }

    private func load() async { messages = (try? await store.messages()) ?? messages }
}

/// A person has to block the lines with the network first, so this asks for it. Admin has the button that finishes it.
struct DeleteAccountView: View {
    @Environment(Store.self) private var store
    @State private var asking = false
    @State private var busy = false
    @State private var asked = false
    @State private var problem: String?

    var body: some View {
        Page(L("Delete my account")) {
            if asked {
                EmptyState("checkmark.circle", title: L("Request sent"), text: L("We delete your account within 30 days.")) { EmptyView() }
            } else {
                Section {
                    Button(L("Delete my account"), role: .destructive) { asking = true }
                        .disabled(busy)
                        .confirmationDialog(L("Delete your account?"), isPresented: $asking, titleVisibility: .visible) {
                            Button(L("Delete my account"), role: .destructive) { ask() }
                            Button(L("Keep it"), role: .cancel) {}
                        } message: {
                            Text(L("Your lines stop working. This can’t be undone."))
                        }
                    if let problem { ProblemText(problem) }
                } footer: {
                    Text(L("We do this within 30 days. Your lines stop working, your details are deleted and data you haven’t used is lost. We keep only the records the law asks us to keep. Your AUTHENTIC account isn’t ours, so it stays."))
                }
            }
        }
        .task { asked = (try? await store.messages())?.contains(where: \.asksToDelete) ?? asked }
    }

    private func ask() {
        busy = true
        problem = nil
        Task {
            do {
                try await store.deleteAccount()
                asked = true
            } catch { problem = error.localizedDescription }
            busy = false
        }
    }
}
