import Foundation

/// One phone line: a SIM card or eSIM on the member's account.
struct Line: Codable, Identifiable, Equatable {
    enum Status: String, Codable {
        case assigned, pending, active, blocked, other
        init(from decoder: Decoder) throws {
            self = Status(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other
        }
    }

    var id: String
    var iccid: String
    var msisdn: String
    var status: Status
    var dataUsedMb: Double
    var planId: String?
    var planName: String?
    var planDataLimitMb: Double?
    var apn: String
    var simType: String
    var activationCode: String
    var expiresAt: Date?
    /// A name the member gave it, the same one as on the website.
    var nickname: String?
    /// When the data was last measured.
    var usageAt: Date?
    var country: String?
    var network: String?

    var isEsim: Bool { simType == "esim" }
    var title: String {
        if let nickname, !nickname.isEmpty { return nickname }
        return msisdn.isEmpty ? L(planName ?? "Telebey 5G") : "+\(msisdn)"
    }
    var isMeasured: Bool { usageAt != nil || dataUsedMb > 0 }

    /// nil when the plan has no limit.
    var limitMb: Double? {
        guard let limit = planDataLimitMb, limit > 0 else { return nil }
        return limit
    }
    var leftMb: Double? { limitMb.map { max(0, $0 - dataUsedMb) } }
    var usedShare: Double { limitMb.map { min(1, max(0, dataUsedMb / $0)) } ?? 0 }

    func hasEnded(at now: Date = Date()) -> Bool { expiresAt.map { $0 < now } ?? false }

    /// Whole days until the plan ends, counting today as 0.
    func daysLeft(at now: Date = Date()) -> Int? {
        guard let end = expiresAt, end > now else { return nil }
        return Int(end.timeIntervalSince(now) / 86_400)
    }

    /// What can be used each day so the data lasts until the plan ends. nil when that says little: no limit, nothing left, or the last day.
    func dailyMb(at now: Date = Date()) -> Double? {
        guard status == .active, let left = leftMb, let days = daysLeft(at: now), days > 0 else { return nil }
        let perDay = left / Double(days)
        return perDay >= 102.4 ? perDay : nil
    }

    /// Ended, about to end, or nearly out of data.
    func needsRenewal(at now: Date = Date()) -> Bool {
        guard status == .active else { return false }
        if hasEnded(at: now) { return true }
        if let days = daysLeft(at: now), days < 3 { return true }
        guard let left = leftMb, let limit = limitMb else { return false }
        return left <= limit / 10
    }

    /// How this line is doing, in one word.
    enum Health { case ready, switching, good, endsSoon, low, empty, ended, blocked }

    func health(at now: Date = Date()) -> Health {
        switch status {
        case .assigned: return .ready
        case .pending: return .switching
        case .blocked, .other: return .blocked
        case .active:
            if hasEnded(at: now) { return .ended }
            if let left = leftMb, let limit = limitMb {
                if left <= 0 { return .empty }
                if left <= limit / 10 { return .low }
            }
            if let days = daysLeft(at: now), days < 3 { return .endsSoon }
            return .good
        }
    }

    /// The two halves of LPA:1$address$code, for phones that ask for them apart.
    var esimParts: (address: String, code: String)? {
        let parts = activationCode.components(separatedBy: "$")
        guard isEsim, parts.count >= 3, !parts[1].isEmpty, !parts[2].isEmpty else { return nil }
        return (parts[1], parts[2])
    }

    /// Only a line that stopped can leave the account. The website checks this too.
    func canBeRemoved(at now: Date = Date()) -> Bool { status == .blocked || (status == .active && hasEnded(at: now)) }

    /// Top-ups that make sense for this line.
    func topUps(from all: [Plan], at now: Date = Date()) -> [Plan] {
        guard status == .active, !hasEnded(at: now) else { return [] }
        return all.filter { ($0.dataLimitMb ?? 0) <= 0 || limitMb != nil }
    }

    /// Opens the iPhone's own "Add eSIM" screen. Works from iOS 17.4.
    var esimInstallURL: URL? {
        guard isEsim, activationCode.hasPrefix("LPA:") else { return nil }
        var parts = URLComponents(string: "https://esimsetup.apple.com/esim_qrcode_provisioning")
        parts?.queryItems = [URLQueryItem(name: "carddata", value: activationCode)]
        return parts?.url
    }
}

struct Plan: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var description: String
    var dataLabel: String
    var priceCents: Int
    var validityDays: Int
    var features: [String]
    var popular: Bool
    var dataLimitMb: Double?
    /// local, regional or global.
    var coverage: String?
    /// Where it works, in English.
    var countries: [String]?

    func works(in search: String) -> Bool {
        let wanted = search.trimmingCharacters(in: .whitespaces)
        return wanted.isEmpty || (countries ?? []).contains { $0.localizedCaseInsensitiveContains(wanted) || L($0).localizedCaseInsensitiveContains(wanted) }
    }
}

struct Country: Decodable, Identifiable {
    var id: String
    var name: String
    var flag: String
}

/// A Telebey store in town.
struct Shop: Decodable, Identifiable {
    var id: String
    var name: String
    var address: String
    var phone: String
    var hours: String

    var map: URL? {
        var parts = URLComponents(string: "https://maps.apple.com/")
        parts?.queryItems = [URLQueryItem(name: "q", value: "\(name), \(address)")]
        return parts?.url
    }
    var call: URL? {
        let digits = phone.filter { $0.isNumber || $0 == "+" }
        return digits.isEmpty ? nil : URL(string: "tel:\(digits)")
    }
}

struct Product: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var description: String
    var priceCents: Int
    var category: String
    var stock: Int
    var image: String

    /// Prepaid SIMs in the shop. They come from the SIM stock, so the shelf count says nothing about them.
    var isSim: Bool { category == "Plans" }
    var isSoldOut: Bool { !isSim && stock <= 0 }
    var most: Int { isSim ? 10 : min(stock, 99) }

    /// iPhones don't open SVG pictures, so the drawn ones are also there as PNG.
    func picture(on site: URL) -> URL? {
        guard !image.isEmpty else { return nil }
        let path = image.hasSuffix(".svg") ? String(image.dropLast(4)) + ".png" : image
        return URL(string: path, relativeTo: site)?.absoluteURL
    }
}

/// One row of an order that is about to be placed.
struct CheckoutItem: Equatable {
    var id: String
    var name: String
    var priceCents: Int
    var quantity: Int
    var isSim: Bool

    init(plan: Plan) { (id, name, priceCents, quantity, isSim) = (plan.id, plan.name, plan.priceCents, 1, true) }
    init(product: Product, quantity: Int) { (id, name, priceCents, self.quantity, isSim) = (product.id, product.name, product.priceCents, quantity, product.isSim) }
}

struct Address: Codable, Equatable {
    var name = "", phone = "", address = "", city = "", postcode = "", country = ""

    var isComplete: Bool {
        ![name, phone, address, city, country].contains { $0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}

struct Order: Codable, Identifiable, Equatable {
    enum Status: String, Codable {
        case processing, paid, fulfilled, cancelled, other
        init(from decoder: Decoder) throws {
            self = Status(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .other
        }
    }
    struct Item: Codable, Equatable {
        var productName: String
        var variantName: String
        var unitPrice: Int
        var quantity: Int
    }

    var id: String
    var items: [Item]
    var totalCents: Int
    var status: Status
    var shipping: Address?
    var tracking: String
    var createdAt: Date
    var refundedCents: Int?
    /// The payment was made, but the bank is still busy with it.
    var paying: Bool?

    var statusText: String {
        switch status {
        case .processing: return paying == true ? L("Checking your payment") : L("Waiting for payment")
        case .paid: return L("Paid, getting it ready")
        case .fulfilled: return L("Done")
        case .cancelled: return L("Cancelled")
        case .other: return L("In progress")
        }
    }
    /// How far it is: ordered, paid, done. nil when it was cancelled.
    var step: Int? {
        switch status {
        case .processing: return 1
        case .paid: return 2
        case .fulfilled: return 3
        case .cancelled, .other: return nil
        }
    }
}

struct Profile: Codable, Equatable {
    var displayName: String
    var email: String
    var phone: String
    var billingAlerts: Bool
}

struct SupportMessage: Codable, Identifiable, Equatable {
    var id: String
    var kind: String?
    var subject: String
    var message: String
    var status: String
    var createdAt: Date

    var statusText: String { status == "resolved" ? L("Resolved") : L("Open") }
    var asksToDelete: Bool { kind == "delete" && status != "resolved" }
}

/// What an order costs besides the plan, and how it can be delivered and paid.
struct Checkout: Codable, Equatable {
    var esimAvailable = false
    /// Missing on servers from before this was added, and then a card can always be ordered.
    var cardAvailable: Bool?
    var cardPayments = false
    var deliveryCents: Int?
    var countries: [String] = []
    var lastAddress: Address?
}
