import Foundation

enum APIError: LocalizedError, Equatable {
    case signedOut
    case offline
    case server(String)

    var errorDescription: String? {
        switch self {
        case .signedOut: return L("Sign in again to continue.")
        case .offline: return L("We couldn’t reach Telebey. Check your connection and try again.")
        case .server(let text): return LServer(text)
        }
    }
}

/// Talks to the Telebey website's API. Signing in sets a cookie, which URLSession keeps and sends back by itself.
struct API {
    let base: URL
    private let session: URLSession

    init(base: URL = API.configuredBase) {
        self.base = base
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieStorage = .shared
        session = URLSession(configuration: config)
    }

    /// TELEBEY_SERVER in the Xcode build settings.
    static var configuredBase: URL {
        let text = Bundle.main.object(forInfoDictionaryKey: "TelebeyServer") as? String ?? ""
        return URL(string: text.isEmpty ? "https://telebey.com" : text) ?? URL(string: "https://telebey.com")!
    }

    /// A page on the website, in the app's language.
    func page(_ path: String) -> URL { URL(string: "/\(Format.isArabic ? "ar" : "en")/\(path)", relativeTo: base)!.absoluteURL }

    // MARK: Account

    private struct Items<T: Decodable>: Decodable { var items: [T] }
    private struct ProfileBox: Decodable { var profile: Profile }
    private struct OrderBox: Decodable { var order: Order }
    private struct Link: Decodable { var url: URL }
    private struct Nothing: Decodable {}
    private struct Problem: Decodable { var error: String? }

    func profile() async throws -> Profile { (try await get("api/telebey/profile") as ProfileBox).profile }
    func lines() async throws -> [Line] { (try await get("api/telebey/sims") as Items<Line>).items }
    func orders() async throws -> [Order] { (try await get("api/telebey/orders") as Items<Order>).items }
    /// Asks the supplier for new readings first, when there is one.
    func refreshedLines() async throws -> [Line] {
        do { return (try await send("POST", "api/telebey/sims/refresh", [String: String]()) as Items<Line>).items }
        catch APIError.server { return try await lines() }
    }
    func usage() async throws -> Usage { try await get("api/telebey/usage") }
    func notices() async throws -> [Notice] { (try await get("api/telebey/notices") as Items<Notice>).items }
    func readNotices() async throws { let _: Nothing = try await send("PATCH", "api/telebey/notices", [String: String]()) }

    struct Packages: Decodable { var items: [Plan]; var topups: [Plan]? }
    func plans() async throws -> Packages { try await get("api/telebey/plans") }
    func products() async throws -> [Product] { (try await get("api/telebey/products") as Items<Product>).items }
    func countries() async throws -> [Country] { (try await get("api/telebey/countries") as Items<Country>).items }
    func shops() async throws -> [Shop] { (try await get("api/telebey/stores") as Items<Shop>).items }

    private struct Saved: Decodable { var productId: String }
    func saved() async throws -> Set<String> { Set((try await get("api/telebey/wishlist") as Items<Saved>).items.map(\.productId)) }
    /// Saves a product, or takes it off the list when it was already on it.
    func toggleSaved(_ product: Product) async throws -> Set<String> {
        struct Body: Encodable { var productId, productName, variantName: String; var unitPrice: Int; var image: String }
        let body = Body(productId: product.id, productName: product.name, variantName: product.category, unitPrice: product.priceCents, image: product.image)
        return Set((try await send("POST", "api/telebey/wishlist", body) as Items<Saved>).items.map(\.productId))
    }
    func checkout() async throws -> Checkout { try await get("api/telebey/checkout") }
    func messages() async throws -> [SupportMessage] { (try await get("api/telebey/messages") as Items<SupportMessage>).items }

    func save(phone: String, billingAlerts: Bool) async throws -> Profile {
        struct Body: Encodable { var phone: String; var billingAlerts: Bool; var language: String }
        let body = Body(phone: phone, billingAlerts: billingAlerts, language: Format.isArabic ? "ar" : "en")
        return (try await send("PATCH", "api/telebey/profile", body) as ProfileBox).profile
    }

    /// Asks Telebey to delete the account. Admin finishes it.
    func deleteAccount() async throws { let _: Nothing = try await send("DELETE", "api/telebey/profile", [String: String]()) }

    enum MessageKind: String { case support, homenet }

    func sendMessage(_ kind: MessageKind = .support, subject: String, message: String, name: String, email: String) async throws {
        let body = ["kind": kind.rawValue, "name": name, "email": email, "subject": subject, "message": message]
        let _: Nothing = try await send("POST", "api/telebey/messages", body)
    }

    // MARK: Lines and orders

    func switchOn(lineId: String) async throws { let _: Nothing = try await send("POST", "api/telebey/sims/activate", ["simId": lineId]) }
    func switchOn(simNumber: String) async throws { let _: Nothing = try await send("POST", "api/telebey/sims/activate", ["iccid": simNumber]) }

    func block(lineId: String) async throws { let _: Nothing = try await send("POST", "api/telebey/sims/block", ["simId": lineId]) }

    func rename(lineId: String, to name: String) async throws { let _: Nothing = try await send("POST", "api/telebey/sims/rename", ["simId": lineId, "name": name]) }
    func remove(lineId: String) async throws { let _: Nothing = try await send("POST", "api/telebey/sims/remove", ["simId": lineId]) }

    func renew(lineId: String, planId: String) async throws -> Order {
        (try await send("POST", "api/telebey/plans/buy", ["simId": lineId, "planId": planId]) as OrderBox).order
    }

    /// `attempt` stays the same when somebody tries again, so an answer that got lost never makes a second order.
    /// `total` is what they saw. The server refuses when a price has changed.
    func order(_ items: [CheckoutItem], esim: Bool, address: Address?, total: Int?, attempt: String) async throws -> Order {
        struct Item: Encodable { var id: String; var quantity: Int }
        struct Body: Encodable { var cart: String; var items: [Item]; var simType: String; var shipping: Address?; var totalCents: Int? }
        let items = items.map { Item(id: $0.id, quantity: $0.quantity) }
        let body = Body(cart: attempt, items: items, simType: esim ? "esim" : "physical", shipping: address, totalCents: total)
        return (try await send("POST", "api/telebey/orders", body) as OrderBox).order
    }

    func paymentPage(orderId: String) async throws -> URL {
        (try await send("POST", "api/telebey/orders/\(orderId)/pay", [String: String]()) as Link).url
    }
    func cancel(orderId: String) async throws { let _: Nothing = try await send("POST", "api/telebey/orders/\(orderId)/cancel", [String: String]()) }

    // MARK: Signing in with AUTHENTIC

    struct SignInRequest: Decodable {
        var displayCode: String
        var appLink: String
        var qrSvg: String
    }
    enum SignInStatus: String { case pending, claimed, approved, rejected, expired }

    func startSignIn(onThisPhone: Bool) async throws -> SignInRequest {
        do {
            return try await send("POST", "authentic/start", ["channel": onThisPhone ? "app" : "qr", "client": "ios"])
        } catch APIError.server(let code) {
            throw APIError.server(code == "rate_limited" ? "Too many tries. Wait two minutes and try again." : "Sign-in isn’t available right now. Try again later.")
        }
    }

    func signInStatus() async throws -> SignInStatus {
        struct Body: Decodable { var status: String? }
        // The server answers 404 with status "expired" once a request is gone, so the body counts here, not the code.
        let (data, _) = try await raw("GET", "authentic/status", nil)
        guard let status = (try? JSONDecoder().decode(Body.self, from: data))?.status else { return .pending }
        return SignInStatus(rawValue: status) ?? .pending
    }

    func signOut() async {
        _ = try? await raw("POST", "authentic/logout", Data("{}".utf8))
        forgetSession()
    }

    func forgetSession() {
        let store = HTTPCookieStorage.shared
        for cookie in store.cookies(for: base) ?? [] { store.deleteCookie(cookie) }
    }

    // MARK: Requests

    private func get<T: Decodable>(_ path: String) async throws -> T { try decode(try await raw("GET", path, nil)) }

    private func send<T: Decodable, B: Encodable>(_ method: String, _ path: String, _ body: B) async throws -> T {
        try decode(try await raw(method, path, try JSONEncoder().encode(body)))
    }

    private func raw(_ method: String, _ path: String, _ body: Data?) async throws -> (Data, Int) {
        var request = URLRequest(url: base.appending(path: path))
        request.httpMethod = method
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        do {
            let (data, response) = try await session.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw APIError.offline
        }
    }

    private func decode<T: Decodable>(_ answer: (data: Data, code: Int)) throws -> T {
        if answer.code == 401 { throw APIError.signedOut }
        guard (200..<300).contains(answer.code) else {
            let text = (try? JSONDecoder().decode(Problem.self, from: answer.data))?.error
            throw APIError.server(text ?? "Something failed on our side. Try again in a minute.")
        }
        do { return try API.decoder.decode(T.self, from: answer.data) }
        catch { throw APIError.server("Something failed on our side. Try again in a minute.") }
    }

    /// Dates arrive as 2026-12-22T14:49:35.652Z.
    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { from in
            let box = try from.singleValueContainer()
            let text = try box.decode(String.self)
            let precise = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
            guard let date = (try? precise.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text)) else {
                throw DecodingError.dataCorruptedError(in: box, debugDescription: "Not a date: \(text)")
            }
            return date
        }
        return decoder
    }()
}
