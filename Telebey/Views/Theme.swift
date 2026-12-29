import SwiftUI

// The app looks like the rest of the iPhone: Apple's lists, bars, buttons, type and colours, with Telebey's blue on top.
// Playful.swift has the brighter look of a few pages and the SIM cards. The parts below work in both.

extension Color {
    /// Links, icons and what is chosen. Lighter in the dark. See Assets.xcassets.
    static let deep = Color("Deep")
    static let navy = Color(red: 20 / 255, green: 35 / 255, blue: 63 / 255)
    static let sunny = Color(red: 255 / 255, green: 198 / 255, blue: 41 / 255)
}

/// The SIM card outline: rounded, with one corner cut off.
struct SimShape: Shape {
    var notch: CGFloat = 32
    var radius: CGFloat = 20
    /// How soft the two corners of the cut are.
    var bend: CGFloat = 14

    func path(in r: CGRect) -> Path {
        let topRight = CGPoint(x: r.maxX, y: r.minY), bottomRight = CGPoint(x: r.maxX, y: r.maxY)
        let bottomLeft = CGPoint(x: r.minX, y: r.maxY), topLeft = CGPoint(x: r.minX, y: r.minY)
        let before = CGPoint(x: topRight.x - notch, y: topRight.y), after = CGPoint(x: topRight.x, y: topRight.y + notch)
        var p = Path()
        p.move(to: CGPoint(x: r.minX + radius, y: r.minY))
        p.addArc(tangent1End: before, tangent2End: after, radius: bend)
        p.addArc(tangent1End: after, tangent2End: bottomRight, radius: bend)
        p.addArc(tangent1End: bottomRight, tangent2End: bottomLeft, radius: radius)
        p.addArc(tangent1End: bottomLeft, tangent2End: topLeft, radius: radius)
        p.addArc(tangent1End: topLeft, tangent2End: topRight, radius: radius)
        p.closeSubpath()
        return p
    }
}

// MARK: Pages

/// One page of a tab or behind a row: Apple's grouped list, with sections in it.
struct Page<Content: View>: View {
    var title: String
    /// The first page of a tab: a large title, and the member's picture that opens the account pages.
    var isTab: Bool
    var content: Content
    @Environment(Store.self) private var store

    init(_ title: String, isTab: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.isTab = isTab
        self.content = content()
    }

    var body: some View {
        List {
            if let problem = store.problem { Section { ProblemText(problem) } }
            content
        }
        .listStyle(.insetGrouped)
        .safeAreaPadding(.bottom, TabStyle.spaceBelow)
        .toolbar(TabStyle.isBuiltIn ? .automatic : .hidden, for: .tabBar)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(isTab ? .large : .inline)
        .toolbar { if isTab { AccountItem() } }
        .refreshable { await store.refresh(asking: true) }
    }
}

struct AccountItem: ToolbarContent {
    var body: some ToolbarContent {
        if #available(iOS 26.0, *) {
            // The picture has its own shape, so it goes without the round glass.
            ToolbarItem(placement: .topBarTrailing) { AccountButton() }.sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarTrailing) { AccountButton() }
        }
    }
}

/// The member's picture at the top of every tab.
struct AccountButton: View {
    @Environment(Store.self) private var store

    var body: some View {
        Button { store.showsAccount = true } label: { Avatar(size: 36).overlay(alignment: .topTrailing) { UnreadBadge(count: store.unread).offset(x: 6, y: -5) } }
            .buttonStyle(.plain)
            .accessibilityLabel(store.unread > 0 ? L("Account, new notifications: {n}", ["n": String(store.unread)]) : L("Account"))
    }
}

/// How many notifications are new. Nothing when there are none.
struct UnreadBadge: View {
    var count: Int

    var body: some View {
        if count > 0 {
            Text(verbatim: count > 9 ? "9+" : String(count)).font(.caption2.bold()).foregroundStyle(.white)
                .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                .background(Capsule().fill(.red))
                .accessibilityHidden(true)
        }
    }
}

extension View {
    /// Puts something in a list without the white row behind it, such as a large button.
    func bareRow() -> some View { listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden) }
}

// MARK: Buttons

/// Apple's large button, over the full width.
struct BigButton: PrimitiveButtonStyle {
    enum Look { case main, dark, soft }
    var look: Look = .main
    @Environment(\.playful) private var playful

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        if playful {
            Button(configuration).buttonStyle(PlayfulButton(look: look))
        } else if look == .soft {
            system(configuration).buttonStyle(.bordered)
        } else {
            system(configuration).buttonStyle(.borderedProminent)
        }
    }

    private func system(_ configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label.fontWeight(.semibold).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
        .controlSize(.large)
    }
}

/// A button for something that takes a moment. It shows that it is working and reports what went wrong.
struct WorkButton: View {
    /// `row` is a line of a list, the others are large buttons.
    enum Look { case main, soft, dark, row }
    var title: String
    var look: Look = .main
    var action: @MainActor () async throws -> Void
    @State private var working = false
    @State private var successes = 0
    @State private var problem: String?

    init(_ title: String, look: Look = .main, action: @escaping @MainActor () async throws -> Void) {
        self.title = title
        self.look = look
        self.action = action
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if look == .row { button } else { button.buttonStyle(BigButton(look: look == .soft ? .soft : look == .dark ? .dark : .main)) }
            // The dark button sits on a yellow card, where red is hard to read.
            if let problem { ProblemText(problem, color: look == .dark ? .navy : .red) }
        }
    }

    private var button: some View {
        Button {
            working = true
            problem = nil
            Task {
                do {
                    try await action()
                    successes += 1
                }
                catch is CancellationError {}
                catch { problem = error.localizedDescription }
                working = false
            }
        } label: {
            if working { ProgressView() } else { Text(title) }
        }
        .disabled(working)
        .sensoryFeedback(.success, trigger: successes)
    }
}

// MARK: Text

struct ProblemText: View {
    var text: String
    var color: Color
    init(_ text: String, color: Color = .red) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
    }
}

/// Something is loading.
struct Waiting: View {
    var body: some View {
        ProgressView().controlSize(.large).frame(maxWidth: .infinity, minHeight: 200).accessibilityLabel(L("One moment"))
    }
}

/// Apple's page for when there is nothing to show yet.
struct EmptyState<Actions: View>: View {
    var symbol: String
    var title: String
    var text: String
    var actions: Actions

    init(_ symbol: String, title: String, text: String, @ViewBuilder actions: () -> Actions) {
        self.symbol = symbol
        self.title = title
        self.text = text
        self.actions = actions()
    }

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(text)
        } actions: {
            VStack(spacing: 10) { actions }.frame(maxWidth: 420)
        }
        .bareRow()
    }
}

/// Shown on pages that need an account.
struct SignInPrompt: View {
    var text: String
    @Environment(Store.self) private var store
    @State private var signingIn = false

    var body: some View {
        Group {
            if store.account == .checking {
                Waiting()
            } else {
                StickerState("hello", title: L("Sign in to Telebey"), text: text) {
                    Button(L("Sign in with AUTHENTIC")) { signingIn = true }.buttonStyle(BigButton())
                }
                .sheet(isPresented: $signingIn) { SignInView() }
            }
        }
        .bareRow()
    }
}

/// A label with a value that can be copied.
struct CopyRow: View {
    var label: String
    var value: String
    @State private var copied = false
    @Environment(\.playful) private var playful

    var body: some View {
        Button {
            UIPasteboard.general.string = value
            copied = true
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).font(playful ? .playful(15, .subheadline) : .subheadline).foregroundStyle(.secondary)
                    Text(verbatim: "\u{2066}\(value)\u{2069}").font(playful ? .playful(17, .body, bold: true) : .body).multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: copied ? "checkmark" : "doc.on.doc").font(.subheadline).foregroundStyle(Color.deep).contentTransition(.symbolEffect(.replace))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.success, trigger: copied)
        .accessibilityHint(copied ? L("Copied") : L("Copy"))
    }
}
