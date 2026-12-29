import SwiftUI

struct HelpView: View {
    private var questions: [(ask: String, answer: String)] {
        [
            (L("How do I switch on my SIM?"), L("Put it in your phone, open My data, choose the line and tap Switch on. For a SIM you bought in person, use Switch on a SIM card and type the number printed on it.")),
            (L("I have no internet"), L("Check that Mobile Data is on and your plan hasn’t ended. Then open the line in My data and check that your iPhone uses the APN shown there.")),
            (L("How do I renew or change my plan?"), L("Open the line in My data and tap Renew or top up. The new period starts when the order is paid.")),
            (L("I lost my phone or SIM"), L("Block the SIM right away, here or from another phone. Then message support to get a new one.")),
            (L("Can I keep my phone?"), L("Yes, if it isn’t locked to another network. Choose a plan, put your Telebey SIM in the phone and switch it on in your account.")),
            (L("Am I tied to a contract?"), L("No. You pay for one period at a time and renew when you want.")),
        ]
    }

    var body: some View {
        Page(L("Help center")) {
            Section {
                RowLink(L("Message support"), "bubble.left") { SupportView() }
                RowLink(L("Block a lost or stolen SIM"), "lock") { BlockSimView() }
            }
            Section(L("Questions")) {
                ForEach(questions, id: \.ask) { item in
                    DisclosureGroup(item.ask) { Text(item.answer).foregroundStyle(.secondary) }
                }
            }
            Section {
                RowLink(L("Find a store"), "mappin.and.ellipse") { StoresView() }
                RowLink(L("Countries where it works"), "globe") { CountriesView() }
                RowLink(L("Home internet"), "wifi.router") { HomeInternetView() }
            }
        }
    }
}

/// Choosing which SIM to block.
struct BlockSimView: View {
    @Environment(Store.self) private var store

    var body: some View {
        Page(L("Block a SIM")) {
            if !store.hasAccount {
                SignInPrompt(text: L("Sign in, so we know which SIM is yours."))
            } else if store.lines.isEmpty {
                EmptyState("simcard", title: L("No SIMs on your account"), text: L("Bought one in person? Message support to block it.")) { EmptyView() }
                NavigationLink(L("Message support")) { SupportView() }
            } else {
                ForEach(store.sortedLines) { line in
                    Section {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(line.title)
                                if let plan = line.planName, L(plan) != line.title { Text(L(plan)).font(.subheadline).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            HealthLabel(health: line.health())
                        }
                        BlockButton(line: line)
                    }
                }
                Text(L("Lost it, or was it stolen? Block it here. To get it unblocked later, message support.")).font(.footnote).foregroundStyle(.secondary).listRowBackground(Color.clear)
            }
        }
    }
}

/// Blocks one SIM after asking, or says that it is blocked.
struct BlockButton: View {
    var line: Line
    @Environment(Store.self) private var store
    @State private var asking = false
    @State private var working = false
    @State private var problem: String?

    var body: some View {
        if line.status == .blocked {
            Label(L("Blocked. Support has a message about it."), systemImage: "lock.fill").font(.subheadline)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Button(role: .destructive) { asking = true } label: {
                    if working { ProgressView() } else { Text(L("Block this SIM")) }
                }
                .tint(.red)
                .disabled(working)
                if let problem { ProblemText(problem) }
            }
            .confirmationDialog(L("Block {line}?", ["line": line.title]), isPresented: $asking, titleVisibility: .visible) {
                Button(L("Block this SIM"), role: .destructive) { block() }
                Button(L("Keep it"), role: .cancel) {}
            } message: {
                Text(L("We tell the network right away. Calls, texts and data stop once it has blocked the SIM. Only support can unblock it."))
            }
        }
    }

    private func block() {
        working = true
        problem = nil
        Task {
            do { try await store.block(line) } catch { problem = error.localizedDescription }
            working = false
        }
    }
}
