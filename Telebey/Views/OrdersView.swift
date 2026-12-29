import SwiftUI

struct OrdersView: View {
    @Environment(Store.self) private var store

    var body: some View {
        NavigationStack {
            Page(L("Orders"), isTab: true) {
                if !store.hasAccount {
                    SignInPrompt(text: L("Sign in to see your orders."))
                } else if store.orders.isEmpty {
                    EmptyState("shippingbox", title: L("No orders yet"), text: L("Everything you order appears here.")) {
                        Button(L("See plans")) { store.tab = .plans }.buttonStyle(BigButton())
                    }
                } else {
                    ForEach(store.orders) { OrderSection(order: $0) }
                }
            }
        }
    }
}

struct OrderSection: View {
    var order: Order
    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var payment: PaymentPage?
    @State private var cancelling = false
    @State private var problem: String?

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 2) {
                Text(order.statusText).font(.headline)
                Text(verbatim: order.id + Format.comma + Format.date(order.createdAt)).font(.subheadline).foregroundStyle(.secondary)
                if let step = order.step { ProgressView(value: Double(step), total: 3).padding(.top, 8).accessibilityHidden(true) }
            }
            .padding(.vertical, 2)
            ForEach(Array(order.items.enumerated()), id: \.offset) { _, item in
                LabeledContent {
                    Text(Format.money(item.unitPrice * item.quantity))
                } label: {
                    Text(verbatim: "\(item.quantity) × \(LServer(item.productName))")
                    Text(LServer(item.variantName))
                }
            }
            LabeledContent(L("Total")) { Text(Format.money(order.totalCents)).foregroundStyle(.primary) }.bold()
            if let back = order.refundedCents, back > 0 { LabeledContent(L("Paid back"), value: Format.money(back)) }
            if !order.tracking.isEmpty { CopyRow(label: L("Tracking number"), value: order.tracking) }
            if order.status == .processing, order.paying == true {
                Text(L("Your payment is on its way. We’ll tell you when it’s in.")).font(.subheadline).foregroundStyle(.secondary)
            } else if order.status == .processing {
                if store.checkout.cardPayments {
                    WorkButton(L("Pay by card"), look: .row) { payment = PaymentPage(url: try await store.paymentPage(for: order)) }
                        .sheet(item: $payment) { PaymentView(page: $0) }
                } else {
                    Text(L("We’ll contact you about payment.")).font(.subheadline).foregroundStyle(.secondary)
                }
                Button(L("Cancel order"), role: .destructive) { cancelling = true }
                    // On the button and not on the section, which would hand it to every row.
                    .confirmationDialog(L("Cancel this order?"), isPresented: $cancelling, titleVisibility: .visible) {
                        Button(L("Cancel order"), role: .destructive) {
                            Task {
                                do { try await store.cancel(order) } catch { problem = error.localizedDescription }
                            }
                        }
                        Button(L("Keep it"), role: .cancel) {}
                    }
            }
            if order.status == .paid || order.status == .fulfilled, store.account == .signedIn {
                Button(L("Invoice on the website")) { openURL(store.api.page("billing/\(order.id)")) }
            }
            NavigationLink(L("Help with this order")) { SupportView(subject: order.id) }
            if let problem { ProblemText(problem) }
        }
    }
}
