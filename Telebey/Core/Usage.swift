import Foundation

/// What one line used on one day in one country, as the website measured it.
struct UsageDay: Codable, Equatable {
    var simId: String
    /// 2026-12-22, in UTC.
    var day: String
    var country: String
    var usedMb: Double
}

struct Usage: Decodable {
    var items: [UsageDay]
    /// Minutes between checks with the supplier. nil when readings are entered by hand.
    var everyMinutes: Int?
}

struct UsageBar: Identifiable, Equatable {
    var start: Date
    var usedMb: Double
    var id: Date { start }
}

enum UsagePeriod: String, CaseIterable {
    case day, week, month

    var unit: Calendar.Component {
        switch self {
        case .day: return .day
        case .week: return .weekOfYear
        case .month: return .month
        }
    }
    var count: Int { self == .day ? 30 : 12 }
    var title: String {
        switch self {
        case .day: return L("By day")
        case .week: return L("By week")
        case .month: return L("By month")
        }
    }
    var span: String {
        switch self {
        case .day: return L("in the last 30 days")
        case .week: return L("in the last 12 weeks")
        case .month: return L("in the last 12 months")
        }
    }

    /// Oldest first, with 0 where nothing was measured.
    func bars(_ items: [UsageDay], now: Date = Date(), calendar: Calendar = .current) -> [UsageBar] {
        func start(_ date: Date) -> Date { calendar.dateInterval(of: unit, for: date)?.start ?? date }
        var sums: [Date: Double] = [:]
        for item in items {
            let parts = item.day.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3, let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) else { continue }
            sums[start(date), default: 0] += item.usedMb
        }
        let last = start(now)
        return (0..<count).reversed().compactMap { back in
            calendar.date(byAdding: unit, value: -back, to: last).map { UsageBar(start: start($0), usedMb: sums[start($0)] ?? 0) }
        }
    }
}

/// Something Telebey told the member: data running low, a plan ending, a payment, or a message from a person.
struct Notice: Decodable, Identifiable, Equatable {
    var id: String
    var kind: String
    var title: String
    var text: String
    var values: [String: String]
    var createdAt: Date
    var read: Bool

    /// Messages are written by a person, so they are shown as they are.
    var shownTitle: String { kind == "message" ? title : L(title) }
    var shownText: String {
        guard kind != "message" else { return text }
        var shown = values
        if let date = shown["date"].flatMap({ try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse($0) }) { shown["date"] = Format.date(date) }
        if let line = shown["line"] { shown["line"] = LServer(line) }
        return L(text, shown)
    }
    /// The phone reminds of these by itself, see Reminders.
    var isAboutEnding: Bool { kind == "expiring" || kind == "ended" }
}
