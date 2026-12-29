import Foundation
import Observation

/// Everything the screens show, and everything a member can do.
@MainActor @Observable
final class Store {
    enum Account { case checking, signedOut, signedIn }

    private(set) var account: Account = .checking
    private(set) var lines: [Line] = []
    private(set) var orders: [Order] = []
    private(set) var plans: [Plan] = []
    private(set) var topUps: [Plan] = []
    private(set) var notices: [Notice] = []
    private(set) var products: [Product] = []
    /// Product id and how many. Kept on the phone until it is ordered.
    private(set) var cart = UserDefaults.standard.dictionary(forKey: "cart") as? [String: Int] ?? [:]
    /// Products with a heart, by id.
    private(set) var saved: Set<String> = []
    private(set) var checkout = Checkout()
    private(set) var profile: Profile?
    /// The member's own picture, as a small JPEG.
    private(set) var photo: Data?
    private(set) var updated: Date?
    private(set) var problem: String?
    var tab: Tab = .data
    /// A line that just started working, until the member has seen it.
    var justOn: Line?
    /// The account pages, opened from the member's picture.
    var showsAccount = false

    enum Tab: Hashable { case data, plans, shop, orders }

    let api: API
    /// Goes up on every sign-out, so an answer that was still on its way is dropped.
    private var round = 0

    init(api: API = API()) { self.api = api }

    var hasAccount: Bool { account == .signedIn }

    /// Lines that need something first, then the rest.
    var sortedLines: [Line] {
        func rank(_ line: Line) -> Int {
            switch line.status {
            case .assigned: return 0
            case .pending: return 1
            case .active: return 2
            case .blocked, .other: return 3
            }
        }
        return lines.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
    }

    // MARK: Loading

    func start() async {
        if let saved = Snapshot.load() {
            show(saved)
            account = .signedIn
        }
        await refresh()
    }

    /// Call this once AUTHENTIC has approved.
    func signedIn() async {
        // A refresh from just before may still answer "signed out". It doesn't count any more.
        round += 1
        await refresh()
    }

    /// `asking` also has the website check the lines with the supplier, for pulling down.
    func refresh(asking: Bool = false) async {
        let started = round
        async let plansNow = try? api.plans()
        async let productsNow = try? api.products()
        async let checkoutNow = try? api.checkout()
        async let savedNow = try? api.saved()
        async let noticesNow = try? api.notices()
        do {
            async let profileNow = api.profile()
            async let linesNow = asking ? api.refreshedLines() : api.lines()
            async let ordersNow = api.orders()
            let fresh = Snapshot(profile: try await profileNow, lines: try await linesNow, orders: try await ordersNow, date: Date())
            guard started == round else { return }
            show(fresh)
            fresh.save()
            account = .signedIn
            problem = nil
            if let value = await savedNow { saved = value }
            if let value = await noticesNow {
                notices = value
                Reminders.seen(value)
            }
            await Reminders.update(for: lines)
            await moveNames()
        } catch APIError.signedOut {
            guard started == round else { return }
            forget()
        } catch is CancellationError {
        } catch {
            guard started == round else { return }
            problem = error.localizedDescription
            if account == .checking { account = .signedOut }
        }
        if let value = await plansNow {
            plans = value.items
            topUps = value.topups ?? []
        }
        if let value = await productsNow { products = value }
        if let value = await checkoutNow { checkout = value }
    }

    /// The line that started working since the last time we looked, also when that was yesterday.
    nonisolated static func lineSwitchedOn(from old: [Line], to new: [Line]) -> Line? {
        new.first { line in line.status == .active && !line.hasEnded() && old.contains { $0.id == line.id && ($0.status == .assigned || $0.status == .pending) } }
    }

    private func show(_ snapshot: Snapshot) {
        if let line = Store.lineSwitchedOn(from: lines, to: snapshot.lines) { justOn = line }
        profile = snapshot.profile
        photo = Photo.load(for: snapshot.profile.email)
        lines = snapshot.lines
        orders = snapshot.orders
        updated = snapshot.date
    }

    private func forget() {
        round += 1
        account = .signedOut
        profile = nil
        photo = nil
        lines = []
        justOn = nil
        saved = []
        notices = []
        orders = []
        updated = nil
        checkout.lastAddress = nil
        problem = nil
        Snapshot.delete()
        Reminders.clear()
    }

    // MARK: Cart

    /// Only what is still sold. Cheap enough to work out each time.
    var cartItems: [(product: Product, quantity: Int)] {
        products.compactMap { product in cart[product.id].map { (product, product.isSoldOut ? $0 : min($0, product.most)) } }
    }
    var cartCount: Int { cartItems.reduce(0) { $0 + $1.quantity } }

    func setCart(_ product: Product, _ quantity: Int) {
        cart[product.id] = quantity > 0 ? min(quantity, product.most) : nil
        UserDefaults.standard.set(cart, forKey: "cart")
    }

    func emptyCart() {
        cart = [:]
        UserDefaults.standard.removeObject(forKey: "cart")
    }

    // MARK: Account

    func signOut() async {
        await api.signOut()
        UserDefaults.standard.removeObject(forKey: Store.namesKey)
        Photo.delete()
        forget()
        await refresh()
    }

    /// Kept only on this phone.
    func setPhoto(_ jpeg: Data?) {
        photo = jpeg
        guard account == .signedIn, let owner = profile?.email else { return }
        if let jpeg { Photo(owner: owner, jpeg: jpeg).save() } else { Photo.delete() }
    }

    private func requireAccount() throws {
        if account != .signedIn { throw APIError.signedOut }
    }

    /// Runs one change, then loads the account again.
    private func change<T>(_ work: @MainActor () async throws -> T) async throws -> T {
        try requireAccount()
        do {
            let result = try await work()
            await refresh()
            return result
        } catch APIError.signedOut {
            forget()
            throw APIError.signedOut
        }
    }

    // MARK: Names, notifications and saved products

    private static let namesKey = "lineNames"

    /// Names used to stay on the phone. This brings them to the account once, without replacing one that is there.
    private func moveNames() async {
        guard let names = UserDefaults.standard.dictionary(forKey: Store.namesKey) as? [String: String] else { return }
        for index in lines.indices where (lines[index].nickname ?? "").isEmpty {
            guard let name = names[lines[index].id] else { continue }
            let id = lines[index].id
            // Offline: try again next time.
            guard (try? await api.rename(lineId: id, to: name)) != nil else { return }
            if let now = lines.firstIndex(where: { $0.id == id }) { lines[now].nickname = name }
        }
        UserDefaults.standard.removeObject(forKey: Store.namesKey)
    }

    func setName(_ name: String, for line: Line) async throws { try await change { try await api.rename(lineId: line.id, to: name) } }

    /// Takes a finished line off the account. The SIM or eSIM stays as it is, also on the phone.
    func remove(_ line: Line) async throws { try await change { try await api.remove(lineId: line.id) } }

    func usage() async throws -> Usage {
        try requireAccount()
        return try await api.usage()
    }

    var unread: Int { notices.filter { !$0.read }.count }

    func readNotices() async {
        guard unread > 0, (try? await api.readNotices()) != nil else { return }
        for index in notices.indices { notices[index].read = true }
    }

    func toggleSaved(_ product: Product) async {
        let before = saved
        if saved.remove(product.id) == nil { saved.insert(product.id) }
        guard account == .signedIn else { return }
        do { saved = try await api.toggleSaved(product) } catch {
            saved = before
            problem = error.localizedDescription
        }
    }

    // MARK: Changes

    func switchOn(_ line: Line) async throws { try await change { try await api.switchOn(lineId: line.id) } }

    func switchOn(simNumber: String) async throws {
        try await change { try await api.switchOn(simNumber: simNumber.filter(\.isNumber)) }
    }

    func block(_ line: Line) async throws { try await change { try await api.block(lineId: line.id) } }

    func renew(_ line: Line, with plan: Plan) async throws -> Order { try await change { try await api.renew(lineId: line.id, planId: plan.id) } }

    /// Leave the address out when everything is an eSIM.
    func order(_ items: [CheckoutItem], esim: Bool, address: Address?, total: Int? = nil, attempt: String = UUID().uuidString) async throws -> Order {
        do {
            return try await change { try await api.order(items, esim: esim, address: address, total: total, attempt: attempt) }
        } catch APIError.server(let text) {
            await refresh() // a price or the stock has changed
            throw APIError.server(text)
        }
    }

    /// The same item at the price from the last refresh.
    func priced(_ item: CheckoutItem) -> CheckoutItem {
        var item = item
        item.priceCents = plans.first { $0.id == item.id }?.priceCents ?? products.first { $0.id == item.id }?.priceCents ?? item.priceCents
        return item
    }

    func cancel(_ order: Order) async throws { try await change { try await api.cancel(orderId: order.id) } }

    func paymentPage(for order: Order) async throws -> URL {
        try requireAccount()
        return try await api.paymentPage(orderId: order.id)
    }

    func save(phone: String, billingAlerts: Bool) async throws {
        try await change { _ = try await api.save(phone: phone, billingAlerts: billingAlerts) }
    }

    func messages() async throws -> [SupportMessage] {
        try requireAccount()
        return try await api.messages()
    }

    func sendMessage(subject: String, message: String) async throws {
        try requireAccount()
        guard let profile else { throw APIError.signedOut }
        try await api.sendMessage(subject: subject, message: message, name: profile.displayName, email: profile.email)
    }

    func deleteAccount() async throws {
        try requireAccount()
        try await api.deleteAccount()
    }

    /// Works without an account too.
    func askForHomeInternet(name: String, email: String, address: String) async throws {
        try await api.sendMessage(.homenet, subject: "HomeNet request", message: "Address: \(address)", name: name, email: email)
    }
}

/// The last loaded account, kept on the phone so it opens at once and still shows something offline.
struct Snapshot: Codable {
    var profile: Profile
    var lines: [Line]
    var orders: [Order]
    var date: Date

    private static var file: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("account.json")
    }

    static func load() -> Snapshot? {
        guard let file, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    func save() {
        guard let file = Snapshot.file, let data = try? JSONEncoder().encode(self) else { return }
        #if os(iOS)
        // Locked with the phone, and left out of backups.
        try? data.write(to: file, options: [.atomic, .completeFileProtection])
        var target = file
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
        #else
        try? data.write(to: file, options: .atomic)
        #endif
    }

    static func delete() {
        if let file { try? FileManager.default.removeItem(at: file) }
    }
}
