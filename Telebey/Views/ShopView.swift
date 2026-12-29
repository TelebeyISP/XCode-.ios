import SwiftUI

/// Phones, routers and accessories.
struct ShopView: View {
    @Environment(Store.self) private var store
    @State private var category: String?
    @State private var onlySaved = false
    @State private var search = ""

    private var categories: [String] {
        store.products.reduce(into: []) { list, product in if !list.contains(product.category) { list.append(product.category) } }
    }
    private var shown: [Product] { store.products.filter {
        (category == nil || $0.category == category) && (!onlySaved || store.saved.contains($0.id))
            && (search.isEmpty || L($0.name).localizedCaseInsensitiveContains(search) || $0.name.localizedCaseInsensitiveContains(search))
    } }

    var body: some View {
        NavigationStack {
            Page(L("Shop"), isTab: true) {
                if store.products.isEmpty {
                    EmptyState("bag", title: L("Nothing in the shop yet"), text: L("Pull down to try again.")) { EmptyView() }
                } else {
                    if store.cartCount > 0 { Section { RowLink(L("Cart ({n})", ["n": String(store.cartCount)]), "cart") { CartView() } } }
                    if shown.isEmpty { Text(L("Nothing found. Try another word.")) }
                    ForEach(categories.filter { name in shown.contains { $0.category == name } }, id: \.self) { name in
                        Section(L(name)) {
                            ForEach(shown.filter { $0.category == name }) { product in
                                NavigationLink { ProductView(product: product) } label: { ProductRow(product: product) }
                            }
                        }
                    }
                }
            }
            .searchable(!store.products.isEmpty, text: $search, prompt: L("Search the shop"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !store.products.isEmpty {
                        Menu {
                            Picker(L("Show"), selection: $category) {
                                Text(L("All")).tag(String?.none)
                                ForEach(categories, id: \.self) { Text(L($0)).tag(String?.some($0)) }
                            }
                            if !store.saved.isEmpty || onlySaved { Toggle(L("Saved items"), isOn: $onlySaved) }
                        } label: {
                            Label(L("Show"), systemImage: category == nil && !onlySaved ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                        }
                    }
                }
            }
        }
    }
}

struct ProductRow: View {
    var product: Product

    var body: some View {
        HStack(spacing: 14) {
            ProductPicture(product: product).frame(width: 72, height: 72)
            VStack(alignment: .leading, spacing: 2) {
                Text(L(product.name))
                Text(product.isSoldOut ? L("Out of stock") : Format.money(product.priceCents)).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct ProductPicture: View {
    var product: Product
    @Environment(Store.self) private var store

    var body: some View {
        Color(.tertiarySystemFill)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                AsyncImage(url: product.picture(on: store.api.base)) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { Image(systemName: "photo").foregroundStyle(.secondary) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct ProductView: View {
    var product: Product
    @Environment(Store.self) private var store

    private var inCart: Int { store.cart[product.id] ?? 0 }

    var body: some View {
        Page(L(product.name)) {
            ProductPicture(product: product).bareRow()
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L(product.name)).font(.title2.bold())
                    Text(Format.money(product.priceCents)).font(.title3).foregroundStyle(.secondary)
                }
                Text(L(product.description))
                if product.isSoldOut { Text(L("Out of stock")).foregroundStyle(.secondary) } else if inCart > 0 { QuantityRow(product: product) }
            }
            if inCart > 0 {
                Section { RowLink(L("See cart"), "cart") { CartView() } }
            } else if !product.isSoldOut {
                Button(L("Add to cart")) { store.setCart(product, 1) }.buttonStyle(BigButton()).bareRow()
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if store.hasAccount {
                    let isSaved = store.saved.contains(product.id)
                    Button { Task { await store.toggleSaved(product) } } label: { Label(isSaved ? L("Remove from saved items") : L("Save"), systemImage: isSaved ? "heart.fill" : "heart").contentTransition(.symbolEffect(.replace)) }
                        .sensoryFeedback(.impact, trigger: isSaved)
                }
            }
        }
        .sensoryFeedback(.impact, trigger: inCart)
    }
}

struct QuantityRow: View {
    var product: Product
    @Environment(Store.self) private var store

    private var count: Int { store.cart[product.id] ?? 0 }

    var body: some View {
        // Going below one takes it out of the cart.
        Stepper(value: Binding(get: { count }, set: { store.setCart(product, $0) }), in: 0...max(product.most, count)) {
            LabeledContent(L("Quantity"), value: String(count)).contentTransition(.numericText()).animation(.smooth(duration: 0.25), value: count)
        }
    }
}

struct CartView: View {
    @Environment(Store.self) private var store
    @State private var checkingOut = false

    var body: some View {
        Page(L("Cart")) {
            if store.cartItems.isEmpty {
                EmptyState("cart", title: L("Your cart is empty"), text: L("Add something from the shop.")) { EmptyView() }
            }
            ForEach(store.cartItems, id: \.product.id) { item in
                Section {
                    LabeledContent(L(item.product.name), value: Format.money(item.product.priceCents * item.quantity))
                    if item.product.isSoldOut { ProblemText(L("Out of stock")) } else { QuantityRow(product: item.product) }
                    Button(L("Remove"), role: .destructive) { store.setCart(item.product, 0) }
                }
            }
            if !store.cartItems.isEmpty {
                Button(L("Continue")) { checkingOut = true }.buttonStyle(BigButton())
                    .disabled(store.cartItems.contains { $0.product.isSoldOut })
                    .bareRow()
            }
        }
        .sheet(isPresented: $checkingOut) {
            CheckoutView(title: L("Cart"), items: store.cartItems.map { CheckoutItem(product: $0.product, quantity: $0.quantity) }) { store.emptyCart() }
        }
    }
}
