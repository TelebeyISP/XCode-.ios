import SwiftUI

struct PlansView: View {
    @Environment(Store.self) private var store
    @State private var ordering: Plan?
    @State private var coverage = ""
    @State private var country = ""

    private var coverages: [String] { ["local", "regional", "global"].filter { kind in store.plans.contains { $0.coverage == kind } } }
    private var visible: [Plan] { store.plans.filter { (coverage.isEmpty || $0.coverage == coverage) && $0.works(in: country) } }
    private func name(_ coverage: String) -> String { coverage == "global" ? L("Global") : coverage == "regional" ? L("Regional") : L("Local") }

    private var hasCountries: Bool { store.plans.contains { !($0.countries ?? []).isEmpty } }

    var body: some View {
        NavigationStack {
            Page(L("Plans"), isTab: true) {
                if store.plans.isEmpty {
                    EmptyState("wifi.exclamationmark", title: L("No plans to show"), text: L("Pull down to try again.")) { EmptyView() }
                }
                if coverages.count > 1 {
                    Picker(L("Kind of plan"), selection: $coverage) {
                        Text(L("All")).tag("")
                        ForEach(coverages, id: \.self) { Text(name($0)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .bareRow()
                }
                if visible.isEmpty, !store.plans.isEmpty { Text(L("No plan matches this. Try another country or amount.")) }
                ForEach(visible) { plan in
                    PlanSection(plan: plan) { ordering = plan }
                }
                Section {
                    RowLink(L("Home internet"), "wifi.router") { HomeInternetView() }
                    RowLink(L("Countries where it works"), "globe") { CountriesView() }
                }
            }
            .searchable(hasCountries, text: $country, prompt: L("Search a country"))
            .sheet(item: $ordering) { CheckoutView(title: L($0.name), items: [CheckoutItem(plan: $0)]) }
        }
    }
}

extension View {
    /// Apple's search field under the title, only when there is something to search.
    @ViewBuilder func searchable(_ on: Bool, text: Binding<String>, prompt: String) -> some View {
        if on { searchable(text: text, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(prompt)) } else { self }
    }
}

struct PlanSection: View {
    var plan: Plan
    var choose: () -> Void

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(L(plan.dataLabel)).font(.title2.bold())
                    Spacer(minLength: 12)
                    Text(Format.money(plan.priceCents)).font(.title2)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: plan.popular ? "\(L(plan.name)) · \(L("Our pick"))" : L(plan.name))
                    Spacer(minLength: 12)
                    Text(L("for {n} days", ["n": String(plan.validityDays)]))
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            VStack(alignment: .leading, spacing: 6) {
                Text(L(plan.description))
                if let countries = plan.countries, !countries.isEmpty { Text(L("Works in {countries}", ["countries": countries.map { L($0) }.formatted()])) }
                ForEach(plan.features, id: \.self) { Text(L($0)).foregroundStyle(.secondary) }
            }
            .font(.subheadline)
            Button(L("Choose {name}", ["name": L(plan.name)]), action: choose)
        }
    }
}

/// Orders a plan with a new SIM, or what is in the cart.
struct CheckoutView: View {
    var title: String
    var items: [CheckoutItem]
    var done: () -> Void = {}
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var esim = false
    @State private var address = Address()
    @State private var placed: Order?
    @State private var attempt = UUID().uuidString

    private var hasSim: Bool { items.contains { $0.isSim } }
    private var canChoose: Bool { hasSim && store.checkout.esimAvailable && store.checkout.cardAvailable != false }
    private var getsEsim: Bool { hasSim && store.checkout.esimAvailable && (esim || !canChoose) }
    private var isPosted: Bool { !getsEsim || items.contains { !$0.isSim } }
    private var delivery: Int? { isPosted ? store.checkout.deliveryCents : 0 }
    private var lines: [CheckoutItem] { items.map { store.priced($0) } }
    private var total: Int { lines.reduce(delivery ?? 0) { $0 + $1.priceCents * $1.quantity } }

    var body: some View {
        NavigationStack {
            PlayfulPage {
                if !store.hasAccount {
                    SignInPrompt(text: L("You need an account to order, so we know who it’s for."))
                } else if let order = placed {
                    OrderPlaced(order: order) { dismiss() }
                } else {
                    form
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Close")) { dismiss() } } }
        }
        .onAppear(perform: fill)
        .onChange(of: store.hasAccount) { fill() }
    }

    private func fill() {
        address = store.checkout.lastAddress ?? Address(name: store.profile?.displayName ?? "", phone: store.profile?.phone ?? "")
    }

    @ViewBuilder private var form: some View {
        if canChoose {
            Text(L("How do you want your SIM?")).font(.playfulHeading(22))
            Picker(L("How do you want your SIM?"), selection: $esim) {
                Text(L("SIM card by post")).tag(false)
                Text(L("eSIM")).tag(true)
            }
            .pickerStyle(.segmented)
        } else if getsEsim {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("You get an eSIM")).font(.playfulHeading(22))
                Text(L("That’s a code you scan, so there’s no waiting for the post. Check first that your phone takes one.")).foregroundStyle(.secondary)
            }
        }
        if isPosted {
            Text(L("Where should we send it?")).font(.playfulHeading(22))
            VStack(spacing: 12) {
                PlayfulField(L("Full name"), $address.name, .name)
                PlayfulField(L("Phone number"), $address.phone, .telephoneNumber).keyboardType(.phonePad)
                PlayfulField(L("Address"), $address.address, .fullStreetAddress)
                PlayfulField(L("City"), $address.city, .addressCity)
                PlayfulField(L("Postcode, if you have one"), $address.postcode, .postalCode)
                PlayfulField(L("Country"), $address.country, .countryName)
            }
        }
        VStack(spacing: 10) {
            ForEach(lines, id: \.id) { item in
                sum(item.quantity > 1 ? "\(item.quantity) × \(L(item.name))" : L(item.name), Format.money(item.priceCents * item.quantity))
            }
            if isPosted { sum(L("Delivery"), delivery.map { $0 == 0 ? L("Free") : Format.money($0) } ?? L("Confirmed before you pay")) }
            sum(L("Total"), Format.money(total)).font(.playful(17, .body, bold: true))
        }
        .panel()
        WorkButton(L("Place order")) {
            placed = try await store.order(items, esim: getsEsim, address: isPosted ? address : nil, total: total, attempt: attempt)
            done()
        }
        .disabled(isPosted && !address.isComplete)
        Text(L("Prices are in US dollars.")).font(.playful(15, .subheadline)).foregroundStyle(.secondary)
    }

    private func sum(_ label: String, _ value: String) -> some View {
        HStack { Text(label); Spacer(); Text(value) }
    }
}

/// After an order: pay now when card payment is on, otherwise what happens next.
struct OrderPlaced: View {
    var order: Order
    var close: () -> Void
    @Environment(Store.self) private var store
    @State private var payment: PaymentPage?

    private var current: Order { store.orders.first { $0.id == order.id } ?? order }

    var body: some View {
        StickerState(
            current.status == .processing ? "yalla" : "paid",
            title: current.status == .processing ? L("We’ve got your order") : L("Thanks, it’s paid"),
            text: current.status != .processing ? L("You can follow it under Orders.")
                : current.paying == true ? L("Your payment is on its way. We’ll tell you when it’s in.")
                : store.checkout.cardPayments ? L("Pay by card and we’ll get it ready.")
                : L("You haven’t been charged yet. We’ll contact you about payment.")
        ) {
            if current.status == .processing, current.paying != true, store.checkout.cardPayments {
                WorkButton(L("Pay {price}", ["price": Format.money(order.totalCents)])) { payment = PaymentPage(url: try await store.paymentPage(for: order)) }
            }
            Button(L("Done"), action: close).buttonStyle(BigButton(look: .soft))
        }
        .playful()
        .sensoryFeedback(.success, trigger: current.status == .processing)
        .sheet(item: $payment) { PaymentView(page: $0) }
    }
}
