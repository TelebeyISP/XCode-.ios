import SwiftUI

/// A row that opens another page.
struct RowLink<Destination: View>: View {
    var title: String
    var icon: String
    var destination: Destination

    init(_ title: String, _ icon: String, @ViewBuilder destination: () -> Destination) {
        self.title = title
        self.icon = icon
        self.destination = destination()
    }

    var body: some View {
        NavigationLink { destination } label: { RowLabel(title, icon) }
    }
}

/// What a row looks like: an icon and a few words. The list adds the arrow.
struct RowLabel: View {
    var title: String
    var icon: String

    init(_ title: String, _ icon: String) {
        self.title = title
        self.icon = icon
    }

    var body: some View {
        Label { Text(title).foregroundStyle(Color.primary) } icon: { Image(systemName: icon).foregroundStyle(.tint) }
    }
}

/// Asks for 5G home internet. Support checks coverage at the address first.
struct HomeInternetView: View {
    @Environment(Store.self) private var store
    @State private var name = ""
    @State private var email = ""
    @State private var address = ""
    @State private var sent = false

    var body: some View {
        Page(L("Home internet")) {
            if sent {
                EmptyState("house", title: L("We’ll check your address"), text: L("We look at 5G coverage there and email you.")) { EmptyView() }
            } else {
                Section {
                    TextField(L("Name"), text: $name).textContentType(.name)
                    TextField(L("Email"), text: $email).textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                    TextField(L("Address"), text: $address, axis: .vertical).textContentType(.fullStreetAddress)
                } header: {
                    Text(L("Home internet, no cable"))
                } footer: {
                    Text(L("A 5G router brings the internet in. You plug it into the wall and join the Wi-Fi."))
                }
                Section {
                    WorkButton(L("Check my address"), look: .row) {
                        try await store.askForHomeInternet(name: name, email: email, address: address)
                        sent = true
                    }
                    .disabled(name.isEmpty || !email.contains("@") || address.isEmpty)
                } footer: {
                    Text(L("Sending this doesn’t order anything."))
                }
            }
        }
        .onAppear {
            guard name.isEmpty, email.isEmpty, let profile = store.profile else { return }
            name = profile.displayName
            email = profile.email
        }
    }
}

/// Where a Telebey SIM works.
struct CountriesView: View {
    @Environment(Store.self) private var store
    @State private var countries: [Country]?
    @State private var search = ""

    private var shown: [Country] {
        (countries ?? []).filter { search.isEmpty || L($0.name).localizedCaseInsensitiveContains(search) }
            .sorted { L($0.name).localizedCompare(L($1.name)) == .orderedAscending }
    }

    var body: some View {
        Page(L("Countries")) {
            if countries == nil {
                Waiting().bareRow()
            } else if shown.isEmpty {
                EmptyState("globe", title: L("Not on our list yet"), text: L("Message support and ask about it.")) { EmptyView() }
            } else {
                Section {
                    ForEach(shown) { country in
                        HStack(spacing: 12) {
                            Text(country.flag).accessibilityHidden(true)
                            Text(L(country.name))
                        }
                    }
                }
            }
        }
        .searchable(true, text: $search, prompt: L("Search countries"))
        .task { countries = (try? await store.api.countries()) ?? [] }
    }
}

struct StoresView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var shops: [Shop]?

    var body: some View {
        Page(L("Find a store")) {
            if let shops, shops.isEmpty {
                EmptyState("storefront", title: L("No stores listed yet"), text: L("Everything a store does, support can do by message.")) { EmptyView() }
                NavigationLink(L("Message support")) { SupportView() }
            } else if let shops {
                ForEach(shops) { shop in
                    Section {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L(shop.name)).font(.headline)
                            Text(verbatim: shop.address)
                            Text(L("Open {hours}", ["hours": shop.hours])).font(.subheadline).foregroundStyle(.secondary)
                        }
                        if let map = shop.map { Button(L("Directions")) { openURL(map) } }
                        if let call = shop.call { Button(L("Call {phone}", ["phone": shop.phone])) { openURL(call) } }
                    }
                }
            } else {
                Waiting().bareRow()
            }
        }
        .task { shops = (try? await store.api.shops()) ?? [] }
    }
}

enum Appearance: String, CaseIterable {
    static let setting = "appearance"
    case auto, light, dark

    var title: String {
        switch self {
        case .auto: return L("Same as iPhone")
        case .light: return L("Light")
        case .dark: return L("Dark")
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .auto: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @AppStorage(Reminders.setting) private var remind = false
    @AppStorage(Appearance.setting) private var appearance = Appearance.auto
    @AppStorage(AppLock.setting) private var locks = false
    @State private var remindersRefused = false
    @State private var lockRefused = false

    var body: some View {
        Page(L("Settings")) {
            Section {
                Picker(L("Appearance"), selection: $appearance) {
                    ForEach(Appearance.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Button(L("Language")) { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
            }
            Section {
                Toggle(L("Remind me two days before a plan ends"), isOn: Binding(get: { remind }, set: { on in Task { await setReminders(on) } }))
                if remindersRefused { ProblemText(L("Allow notifications for Telebey in iPhone Settings first.")) }
            } footer: {
                Text(L("Also tells you when data runs low, when your iPhone lets Telebey check in the background."))
            }
            Section {
                Toggle(L("Lock with Face ID or passcode"), isOn: Binding(get: { locks }, set: { on in Task { await setLock(on) } }))
                if lockRefused { ProblemText(L("That didn’t work. Check that your iPhone has a passcode.")) }
            } footer: {
                Text(L("Asks when you open the app or come back after two minutes."))
            }
        }
    }

    private func setReminders(_ on: Bool) async {
        remindersRefused = false
        if on, !(await Reminders.allow()) {
            remindersRefused = true
            return
        }
        remind = on
        await Reminders.update(for: store.account == .signedIn ? store.lines : [])
    }

    /// Turning it off also needs the owner's face, so someone holding the phone can't.
    private func setLock(_ on: Bool) async {
        lockRefused = !(await AppLock.unlock())
        if !lockRefused { locks = on }
    }
}

/// Covers the app until the owner unlocks it.
struct LockView: View {
    var unlocked: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            StickerImage("do-not-disturb", size: 190)
            Text(L("Telebey is locked")).font(.playfulHeading(28)).accessibilityAddTraits(.isHeader)
            WorkButton(L("Unlock")) { await open() }.frame(maxWidth: 420)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .playfulStyle()
        .task { await open() }
    }

    private func open() async { if await AppLock.unlock() { unlocked() } }
}

/// Gives a line a name such as "Mum" or "Tablet".
struct NameLineView: View {
    var line: Line
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField(L("Name"), text: $name)
                WorkButton(L("Save"), look: .row) {
                    try await store.setName(name, for: line)
                    dismiss()
                }
            }
            .navigationTitle(L("Name this line"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Close")) { dismiss() } } }
        }
        .presentationDetents([.medium])
        .onAppear { name = line.nickname ?? "" }
    }
}
