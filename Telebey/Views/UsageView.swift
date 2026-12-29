import Charts
import SwiftUI

/// How much data was used by day, week or month.
struct UsageView: View {
    /// The line to start with. Empty shows all of them.
    @State var lineId: String
    @Environment(Store.self) private var store
    @State private var usage: Usage?
    @State private var problem: String?
    @State private var period = UsagePeriod.day
    @State private var country = ""
    @State private var picked: Date?

    private var ofLine: [UsageDay] { (usage?.items ?? []).filter { lineId.isEmpty || $0.simId == lineId } }
    private var countries: [String] { Array(Set(ofLine.map(\.country))).filter { !$0.isEmpty }.sorted() }
    private var bars: [UsageBar] { period.bars(ofLine.filter { country.isEmpty || $0.country == country }) }

    var body: some View {
        Page(L("Data use")) {
            Picker(L("Period"), selection: $period) {
                ForEach(UsagePeriod.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .bareRow()
            if let problem { ProblemText(problem) } else if usage == nil { Waiting().bareRow() } else { chart }
            if store.lines.count > 1 {
                Picker(L("Line"), selection: $lineId) {
                    Text(L("All lines")).tag("")
                    ForEach(store.lines) { Text($0.title).tag($0.id) }
                }
            }
            if countries.count > 1 {
                Picker(L("Country"), selection: $country) {
                    Text(L("All countries")).tag("")
                    ForEach(countries, id: \.self) { Text(L($0)).tag($0) }
                }
            }
        }
        .task { await load() }
        .onChange(of: period) { picked = nil }
        .onChange(of: lineId) { country = "" }
    }

    @ViewBuilder private var chart: some View {
        let bars = self.bars
        let total = bars.reduce(0) { $0 + $1.usedMb }
        Section {
            if total == 0 {
                Text(L("Nothing measured in this period."))
            } else {
                let isGigabytes = bars.contains { $0.usedMb >= 1024 }
                let chosen = picked.flatMap { date in bars.last { $0.start <= date } }
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Format.data(chosen?.usedMb ?? total)).font(.title.bold())
                        Text(chosen.map { Format.date($0.start) } ?? period.span).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    Chart(bars) { bar in
                        BarMark(x: .value(L("Period"), bar.start, unit: period.unit), y: .value(isGigabytes ? "GB" : "MB", isGigabytes ? bar.usedMb / 1024 : bar.usedMb))
                            .foregroundStyle(chosen == nil || chosen == bar ? Color.deep : Color.deep.opacity(0.35))
                    }
                    .chartXSelection(value: $picked)
                    .sensoryFeedback(.selection, trigger: chosen?.start)
                    .chartYAxisLabel(isGigabytes ? "GB" : "MB")
                    .frame(height: 220)
                }
                .padding(.vertical, 4)
            }
        } footer: {
            Text(usage?.everyMinutes.map { L("Your lines are checked every {n} minutes. Days are in UTC.", ["n": String($0)]) } ?? L("We enter readings by hand, so your real use can be ahead of this."))
        }
        if !countries.isEmpty, country.isEmpty {
            Section(L("By country, last 12 months")) {
                ForEach(countries.sorted { used(in: $0) > used(in: $1) }, id: \.self) { LabeledContent(L($0), value: Format.data(used(in: $0))) }
            }
        }
    }

    private func used(in name: String) -> Double { ofLine.filter { $0.country == name }.reduce(0) { $0 + $1.usedMb } }

    private func load() async {
        do {
            usage = try await store.usage()
            problem = nil
        } catch { if usage == nil { problem = error.localizedDescription } }
    }
}

struct NoticesView: View {
    @Environment(Store.self) private var store
    /// Kept as they were when the page opened, so new ones stay marked while reading.
    @State private var shown: [Notice] = []

    var body: some View {
        Page(L("Notifications")) {
            if shown.isEmpty {
                EmptyState("bell", title: L("Nothing yet"), text: L("We tell you here when data runs low, a plan ends or an order is paid.")) { EmptyView() }
            }
            ForEach(shown) { notice in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    // A blue dot for new ones, like in Mail.
                    Circle().fill(notice.read ? Color.clear : Color.deep).frame(width: 10, height: 10).accessibilityLabel(notice.read ? "" : L("New")).accessibilityHidden(notice.read)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(notice.shownTitle).font(.headline)
                        Text(notice.shownText).font(.subheadline)
                        Text(Format.date(notice.createdAt)).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .task {
            shown = store.notices
            await store.readNotices()
        }
    }
}
