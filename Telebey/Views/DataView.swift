import SwiftUI

/// The first tab: every line and the data it has left.
struct DataView: View {
    @Environment(Store.self) private var store
    @State private var addingSim = false
    @State private var path: [String] = []

    /// The first line in use comes first, on the yellow card.
    private var lines: [Line] {
        var all = store.sortedLines
        if let main = all.firstIndex(where: { $0.status == .active && !$0.hasEnded() }) { all.insert(all.remove(at: main), at: 0) }
        return all
    }

    var body: some View {
        NavigationStack(path: $path) {
            Page(L("My data"), isTab: true) {
                if !store.hasAccount {
                    SignInPrompt(text: L("See the data you have left, switch on a SIM and renew your plan."))
                } else if store.lines.isEmpty {
                    empty
                } else {
                    if let main = lines.first {
                        Section {
                            SimCard(line: main) { path.append(main.id) } action: { NextStep(line: main, look: .dark) { path.append(main.id) } }
                        }
                        .bareRow()
                    }
                    ForEach(Array(lines.dropFirst())) { line in
                        Section {
                            NavigationLink(value: line.id) { LineSummary(line: line) }
                            NextStep(line: line, look: .row) { path.append(line.id) }
                        }
                    }
                    Section {
                        RowLink(L("Data use"), "chart.bar") { UsageView(lineId: "") }
                        Button { addingSim = true } label: { RowLabel(L("Switch on a SIM card"), "simcard") }
                        RowLink(L("Help center"), "questionmark.circle") { HelpView() }
                        RowLink(L("Block a SIM"), "lock") { BlockSimView() }
                    } footer: {
                        if let updated = store.updated { Text(L("Updated {time}", ["time": updated.formatted(date: .omitted, time: .shortened)])) }
                    }
                }
            }
            .navigationDestination(for: String.self) { LineView(lineId: $0) }
            .sheet(isPresented: $addingSim) { SwitchOnView() }
            .sheet(item: lineJustOn) { LineIsOnView(line: $0) }
        }
    }

    /// Waits while the page for typing a SIM number is open. That one says it itself.
    private var lineJustOn: Binding<Line?> { Binding { addingSim ? nil : store.justOn } set: { store.justOn = $0 } }

    @ViewBuilder private var empty: some View {
        let waiting = store.orders.contains { $0.status == .processing || $0.status == .paid }
        StickerState(
            waiting ? "yalla" : "hello",
            title: waiting ? L("Your order is in") : L("Let’s get you connected"),
            text: waiting ? L("Your SIM shows here once the order is paid.") : L("Choose a plan and we’ll get you a SIM.")
        ) {
            Button(waiting ? L("See my orders") : L("See plans")) { store.tab = waiting ? .orders : .plans }.buttonStyle(BigButton())
            Button(L("Switch on a SIM card")) { addingSim = true }.buttonStyle(BigButton(look: .soft))
        }
        .bareRow()
    }
}

/// A line as a normal row: what is left and until when.
struct LineSummary: View {
    var line: Line

    var body: some View {
        let health = line.health()
        VStack(alignment: .leading, spacing: 10) {
            Text(line.title).font(.headline).lineLimit(1).environment(\.layoutDirection, .leftToRight)
            VStack(alignment: .leading, spacing: 0) {
                Text(line.headline.big).font(line.headline.isNumber ? .largeTitle.bold() : .title3).contentTransition(.numericText())
                Text(line.headline.small).font(.subheadline).foregroundStyle(.secondary)
            }
            if line.status == .active, line.limitMb != nil, line.isMeasured {
                ProgressView(value: 1 - line.usedShare).tint(health == .good ? Color.deep : health.color)
                    .accessibilityLabel(L("{n}% used", ["n": String(Int((line.usedShare * 100).rounded()))]))
            }
            HStack {
                if let plan = line.planName, L(plan) != line.title { Text(L(plan)) } else { Text(line.isEsim ? L("eSIM") : L("SIM card")) }
                Spacer(minLength: 8)
                if let end = line.endText { Text(end) }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .animation(.smooth(duration: 0.6), value: line)
        .accessibilityElement(children: .combine)
    }
}

/// How a line is doing, as a symbol with a word.
struct HealthLabel: View {
    var health: Line.Health

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: health.symbol).foregroundStyle(health.color).accessibilityHidden(true)
            Text(health.name).foregroundStyle(.secondary)
        }
        .font(.subheadline)
        .lineLimit(1)
    }
}

extension Line.Health {
    var name: String {
        switch self {
        case .ready: return L("Ready")
        case .switching: return L("Switching on")
        case .good: return L("Active")
        case .endsSoon: return L("Ends soon")
        case .low: return L("Low data")
        case .empty: return L("No data left")
        case .ended: return L("Ended")
        case .blocked: return L("Blocked")
        }
    }

    var color: Color {
        switch self {
        case .good: return .green
        case .ready, .switching: return .deep
        case .endsSoon, .low: return .orange
        case .empty, .ended, .blocked: return .red
        }
    }

    var symbol: String {
        switch self {
        case .ready: return "power"
        case .switching: return "hourglass"
        case .good: return "checkmark.circle.fill"
        case .endsSoon: return "clock.fill"
        case .low: return "exclamationmark.triangle.fill"
        case .empty, .ended: return "xmark.circle.fill"
        case .blocked: return "lock.fill"
        }
    }
}

/// What this line needs now: the dark button on the yellow card, or the last row of a normal line.
struct NextStep: View {
    var line: Line
    var look: WorkButton.Look
    var open: () -> Void
    @Environment(Store.self) private var store
    @State private var renewing = false

    var body: some View {
        if line.status == .assigned {
            if line.isEsim {
                button(L("Set up your eSIM"), action: open)
            } else {
                WorkButton(L("Switch on"), look: look) { try await store.switchOn(line) }
            }
        } else if line.needsRenewal() {
            button(L("Renew")) { renewing = true }
                .sheet(isPresented: $renewing) { RenewView(line: line).playful(false) }
        }
    }

    @ViewBuilder private func button(_ title: String, action: @escaping () -> Void) -> some View {
        if look == .dark {
            Button(title, action: action).buttonStyle(BigButton(look: .dark))
        } else {
            Button(title, action: action)
        }
    }
}

extension Line {
    var headline: (big: String, small: String, isNumber: Bool) {
        switch status {
        case .assigned: return (L("Ready to switch on"), L("Put it in your phone first"), false)
        case .pending: return (L("Switching on"), L("We’ll have it ready soon"), false)
        case .blocked, .other: return (L("Blocked"), L("Message support for help"), false)
        case .active:
            if hasEnded() { return (L("Plan ended"), L("Renew to get back online"), false) }
            guard let left = leftMb, let limit = limitMb else {
                guard isMeasured else { return (L("Unlimited"), L("no reading yet"), false) }
                return ("\(Format.gigabytes(dataUsedMb)) GB", L("used, no limit on this plan"), true)
            }
            guard isMeasured else { return ("\(Format.gigabytes(limit)) GB", L("in this plan, no reading yet"), true) }
            return ("\(Format.gigabytes(left)) GB", L("left of {total} GB", ["total": Format.gigabytes(limit)]), true)
        }
    }

    /// How much to use a day so the data lasts until the plan ends.
    var dailyTip: String? {
        guard let perDay = dailyMb(), let end = expiresAt else { return nil }
        return L("Use up to {amount} GB a day and it lasts until {date}.", ["amount": Format.gigabytes(perDay), "date": Format.date(end)])
    }

    /// nil when it isn't running, or has no end.
    var endText: String? {
        guard status == .active, let end = expiresAt else { return nil }
        guard let days = daysLeft() else { return L("Ended {date}", ["date": Format.date(end)]) }
        return days == 0 ? L("Ends today") : days == 1 ? L("1 day left") : L("{n} days left", ["n": String(days)])
    }
}

/// Everything about one line.
struct LineView: View {
    var lineId: String
    @Environment(Store.self) private var store

    var body: some View {
        if let line = store.lines.first(where: { $0.id == lineId }) {
            if line.status == .assigned || line.status == .pending { SetUpView(line: line) } else { LineDetails(line: line) }
        } else {
            Page("") { EmptyState("simcard", title: L("This line is gone"), text: L("It isn’t on your account any more.")) { EmptyView() } }
        }
    }
}

struct LineDetails: View {
    var line: Line
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var renewing = false
    @State private var naming = false
    @State private var removing = false
    @State private var problem: String?

    var body: some View {
        Page(line.title) {
            Section { SimCard(line: line) { EmptyView() } }.bareRow()
            Section {
                if line.status == .active {
                    Button(L("Renew or top up")) { renewing = true }.sheet(isPresented: $renewing) { RenewView(line: line) }
                } else {
                    Text(L("You can’t use this SIM any more. Message support to unblock it or get a new one.")).font(.subheadline)
                    NavigationLink(L("Message support")) { SupportView() }
                }
            } footer: {
                if let tip = line.dailyTip { Text(tip) }
            }
            Section {
                if line.status == .active { RowLink(L("Data use"), "chart.bar") { UsageView(lineId: line.id) } }
                Button { naming = true } label: { RowLabel(L("Name this line"), "pencil") }.sheet(isPresented: $naming) { NameLineView(line: line) }
            }
            Section {
                if !line.msisdn.isEmpty { CopyRow(label: L("Phone number"), value: "+\(line.msisdn)") }
                CopyRow(label: L("SIM number"), value: line.iccid)
                if line.status == .active { CopyRow(label: L("APN"), value: line.apn) }
            } footer: {
                if line.status == .active { Text(L("No internet? In iPhone Settings, open Mobile Service, choose this line, then Mobile Data Network, and enter the APN.")) }
            }
            Section {
                if let end = line.expiresAt { LabeledContent(line.hasEnded() ? L("Ended on") : L("Runs until"), value: Format.date(end)) }
                if line.status == .active {
                    if line.isMeasured { LabeledContent(L("Data used"), value: Format.data(line.dataUsedMb)) }
                    if let at = line.usageAt { LabeledContent(L("Data updated"), value: Format.ago(at)) }
                    if let country = line.country, !country.isEmpty { LabeledContent(L("Last seen in"), value: L(country)) }
                    if let network = line.network, !network.isEmpty { LabeledContent(L("Network"), value: network) }
                    if line.esimParts != nil { DisclosureGroup(L("eSIM details")) { EsimCode(line: line) } }
                }
            }
            Section {
                if line.status != .blocked { BlockButton(line: line) }
                if line.canBeRemoved() {
                    Button(L("Remove from my account"), role: .destructive) { removing = true }
                        .confirmationDialog(L("Remove this line from your account? An eSIM stays on your phone until you delete it there."), isPresented: $removing, titleVisibility: .visible) {
                            Button(L("Remove"), role: .destructive) {
                                Task {
                                    do {
                                        try await store.remove(line)
                                        dismiss()
                                    } catch { problem = error.localizedDescription }
                                }
                            }
                            Button(L("Keep it"), role: .cancel) {}
                        }
                    if let problem { ProblemText(problem) }
                }
            }
        }
    }
}

/// A line that isn't in use yet: put it in the phone, then switch it on.
struct SetUpView: View {
    var line: Line
    @Environment(Store.self) private var store
    @State private var naming = false

    var body: some View {
        PlayfulPage {
            if let problem = store.problem { ProblemText(problem) }
            SimCard(line: line) { EmptyView() }
            if line.isEsim, !line.activationCode.isEmpty { EsimSteps(line: line) }
            if line.status == .pending {
                Text(L("We’re switching your line on. Pull down to check again."))
            } else {
                WorkButton(L("Switch on")) { try await store.switchOn(line) }
            }
            VStack(alignment: .leading, spacing: 16) {
                Button { naming = true } label: { Label(L("Name this line"), systemImage: "pencil") }.tint(.deep)
                if !line.msisdn.isEmpty { CopyRow(label: L("Phone number"), value: "+\(line.msisdn)") }
                CopyRow(label: L("SIM number"), value: line.iccid)
                BlockButton(line: line)
            }
            .panel()
        }
        .navigationTitle(line.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(TabStyle.isBuiltIn ? .automatic : .hidden, for: .tabBar)
        .safeAreaPadding(.bottom, TabStyle.spaceBelow)
        .refreshable { await store.refresh(asking: true) }
        .sheet(isPresented: $naming) { NameLineView(line: line).playful(false) }
    }
}

/// Puts an eSIM on this iPhone.
struct EsimSteps: View {
    var line: Line
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Add the eSIM first, then switch it on.")).font(.playful(17, .body, bold: true))
            if let url = line.esimInstallURL {
                Button(L("Add eSIM to this iPhone")) { openURL(url) }.buttonStyle(BigButton(look: .dark))
            } else {
                Text(L("In iPhone Settings, open Mobile Service, then Add eSIM, Use QR Code, Enter Details Manually, and paste this code."))
            }
            EsimCode(line: line)
        }
        .panel()
    }
}

/// What a phone asks for when an eSIM is added by hand.
struct EsimCode: View {
    var line: Line

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let parts = line.esimParts {
                CopyRow(label: L("SM-DP+ address"), value: parts.address)
                CopyRow(label: L("Activation code"), value: parts.code)
            } else {
                CopyRow(label: L("eSIM code"), value: line.activationCode)
            }
            Text(L("This code is only for you. Anyone who has it can take your line.")).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

/// Another period for a line, on the same or a different plan.
struct RenewView: View {
    var line: Line
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var planId = ""
    @State private var placed: Order?

    private var topUps: [Plan] { line.topUps(from: store.topUps) }
    private var plan: Plan? { (store.plans + topUps).first { $0.id == planId } }

    var body: some View {
        NavigationStack {
            Group {
                if let order = placed {
                    PlayfulPage { OrderPlaced(order: order) { dismiss() } }
                } else {
                    List {
                        if !topUps.isEmpty { Section(L("Add to this plan")) { choices(topUps) } }
                        Section {
                            choices(store.plans)
                        } header: {
                            if !topUps.isEmpty { Text(L("Renew with")) }
                        } footer: {
                            Text(L("Pick the plan for {line}. It starts when your order is paid.", ["line": line.title]))
                        }
                        if let plan {
                            WorkButton(L(topUps.contains(plan) ? "Add for {price}" : "Renew for {price}", ["price": Format.money(plan.priceCents)])) { placed = try await store.renew(line, with: plan) }
                                .bareRow()
                        }
                    }
                }
            }
            .navigationTitle(L("Renew"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Close")) { dismiss() } } }
        }
        .onAppear {
            planId = store.plans.contains { $0.id == line.planId } ? line.planId ?? "" : store.plans.first?.id ?? ""
        }
        // Not for the plan that is chosen when the page opens.
        .sensoryFeedback(trigger: planId) { old, _ in old.isEmpty ? nil : .selection }
    }

    private func choices(_ plans: [Plan]) -> some View {
        ForEach(plans) { plan in
            Button { planId = plan.id } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L(plan.name))
                        Text(plan.validityDays > 0 ? L("{data}, {days} days", ["data": L(plan.dataLabel), "days": String(plan.validityDays)]) : L(plan.dataLabel)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(Format.money(plan.priceCents)).foregroundStyle(.secondary)
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint).opacity(plan.id == planId ? 1 : 0).accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(plan.id == planId ? .isSelected : [])
        }
    }
}

/// For a SIM card bought in person: type the number printed on it.
struct SwitchOnView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var number = ""
    @State private var done = false

    var body: some View {
        NavigationStack {
            PlayfulPage {
                if let line = store.justOn {
                    StickerState("full-bars", title: L("Your line is on"), text: L("{line} is switched on and ready to use.", ["line": line.title])) {
                        Button(L("Done")) { dismiss() }.buttonStyle(BigButton())
                    }
                } else if done {
                    StickerState("typing", title: L("We’re on it"), text: L("We’re switching your line on. My data shows when it’s ready.")) {
                        Button(L("Done")) { dismiss() }.buttonStyle(BigButton())
                    }
                } else {
                    Text(L("Put the SIM in your phone, then type the long number printed on the card. It starts with 89."))
                    TextField(L("SIM number"), text: $number)
                        .keyboardType(.numberPad)
                        .textFieldStyle(.roundedBorder)
                        .environment(\.layoutDirection, .leftToRight)
                    WorkButton(L("Switch on")) {
                        try await store.switchOn(simNumber: number)
                        done = true
                    }
                    .disabled(number.filter(\.isNumber).count < 18)
                }
            }
            .navigationTitle(L("Switch on a SIM card"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Close")) { dismiss() } } }
        }
        .onDisappear { store.justOn = nil }
    }
}
