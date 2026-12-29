import Foundation

/// App text. The English sentence is the key, the same way the website does it: `L("Choose {name}", ["name": plan.name])`.
/// Arabic lives in Resources/ar.lproj/Localizable.strings. A text without a translation shows in English.
func L(_ text: String, _ values: [String: String] = [:]) -> String {
    var result = Bundle.main.localizedString(forKey: text, value: text, table: nil)
    for (name, value) in values { result = counted(result, name, value).replacingOccurrences(of: "{\(name)}", with: value) }
    return result
}

/// The noun after a number changes with it. Our sentences are written for 11 and up.
private func counted(_ text: String, _ name: String, _ value: String) -> String {
    guard let n = Int(value), (1...10).contains(n) else { return text }
    let nouns: [(many: String, one: String, two: String?, few: String?)] = [
        ("days", "1 day", nil, nil), ("minutes", "1 minute", nil, nil),
        ("يومًا", "يوم واحد", "يومين", "أيام"), ("دقيقة", "دقيقة واحدة", "دقيقتين", "دقائق"),
    ]
    return nouns.reduce(text) { text, noun in
        let form = n == 1 ? noun.one : n == 2 ? noun.two : noun.few.map { "{\(name)} \($0)" }
        return form.map { text.replacingOccurrences(of: "{\(name)} \(noun.many)", with: $0) } ?? text
    }
}

/// Sentences the server fills in itself, such as "Renew Starter Plan". They are matched back to their pattern to translate them.
func LServer(_ text: String) -> String {
    let direct = L(text)
    if direct != text { return direct }
    let patterns: [(prefix: String, middle: String, suffix: String, key: String, names: [String])] = [
        ("Renew ", "", "", "Renew {plan}", ["plan"]),
        ("Top up ", "", "", "Top up {plan}", ["plan"]),
        ("Adds ", " to ", "", "Adds {data} to {line}", ["data", "line"]),
        ("SIM ending ", "", "", "SIM ending {digits}", ["digits"]),
        ("", "", " a month", "{data} a month", ["data"]),
        ("", " days for ", "", "{days} days for {line}", ["days", "line"]),
        ("", ", ", " days", "{data}, {days} days", ["data", "days"]),
    ]
    for p in patterns where text.hasPrefix(p.prefix) && text.hasSuffix(p.suffix) && text.count > p.prefix.count + p.suffix.count {
        let core = String(text.dropFirst(p.prefix.count).dropLast(p.suffix.count))
        if p.names.count == 1 { return L(p.key, [p.names[0]: LServer(core)]) }
        guard let cut = core.range(of: p.middle) else { continue }
        return L(p.key, [p.names[0]: String(core[..<cut.lowerBound]), p.names[1]: LServer(String(core[cut.upperBound...]))])
    }
    return text
}

enum Format {
    /// Latin digits in both languages, like the website.
    static func locale(arabic: Bool) -> Locale { Locale(identifier: arabic ? "ar@numbers=latn" : "en_GB") }

    static var isArabic: Bool { Bundle.main.preferredLocalizations.first?.hasPrefix("ar") ?? false }

    /// Between the items of a list.
    static var comma: String { isArabic ? "، " : ", " }

    static func gigabytes(_ megabytes: Double) -> String {
        let gb = max(0, megabytes) / 1024
        let rounded = (gb * 10).rounded() / 10
        return rounded >= 10 || rounded == rounded.rounded() ? String(Int(rounded.rounded())) : String(format: "%.1f", rounded)
    }

    static func data(_ megabytes: Double) -> String { megabytes >= 1024 ? "\(gigabytes(megabytes)) GB" : "\(Int(megabytes.rounded())) MB" }

    static func money(_ cents: Int) -> String {
        cents % 100 == 0 ? "$\(cents / 100)" : String(format: "$%d.%02d", cents / 100, abs(cents % 100))
    }

    /// “12 minutes ago”.
    static func ago(_ date: Date) -> String { date.formatted(.relative(presentation: .named).locale(locale(arabic: isArabic))) }

    static func date(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = locale(arabic: isArabic)
        f.dateStyle = .medium
        f.timeStyle = .none
        return f.string(from: date)
    }
}
