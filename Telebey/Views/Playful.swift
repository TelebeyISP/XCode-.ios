import SwiftUI

/// The playful look, with stickers and bright cards, for switching on a SIM, setting one up, ordering, the order that went through
/// and the lock. `.playful()` on the page also changes the shared parts on it.
private struct PlayfulKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var playful: Bool {
        get { self[PlayfulKey.self] }
        set { self[PlayfulKey.self] = newValue }
    }
}

extension View {
    func playful(_ on: Bool = true) -> some View { environment(\.playful, on) }
}

extension Color {
    static let playfulPaper = Color("PlayfulPaper")
    static let playfulPanel = Color("PlayfulPanel")
    static let playfulBlue = Color(red: 11 / 255, green: 98 / 255, blue: 196 / 255)
    static let playfulInk = Color("Ink")
    static let playfulYellow = Color(red: 255 / 255, green: 199 / 255, blue: 44 / 255)
}

extension Font {
    static func playfulHeading(_ size: CGFloat, relativeTo style: Font.TextStyle = .title2) -> Font {
        .custom(Format.isArabic ? "IBMPlexSansArabic-SemiBold" : "Gabarito-ExtraBold", size: size, relativeTo: style)
    }

    static func playful(_ size: CGFloat, _ style: Font.TextStyle, bold: Bool = false) -> Font {
        let name = Format.isArabic ? (bold ? "IBMPlexSansArabic-SemiBold" : "IBMPlexSansArabic-Regular") : (bold ? "HankenGrotesk-Bold" : "HankenGrotesk-Regular")
        return .custom(name, size: size, relativeTo: style)
    }
}

struct StickerImage: View {
    var name: String
    var size: CGFloat
    init(_ name: String, size: CGFloat) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image(name).resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// A sticker that bounces in, and wiggles when you tap it. It stands still with Reduce Motion on.
struct LiveSticker: View {
    var name: String
    var size: CGFloat
    /// Off where a tap already opens something.
    var tappable = true

    // A new name is a new sticker, so it bounces in again.
    var body: some View { Moving(name: name, size: size, tappable: tappable).id(name) }

    private struct Moving: View {
        var name: String
        var size: CGFloat
        var tappable: Bool
        @Environment(\.accessibilityReduceMotion) private var still
        @State private var here = false
        @State private var taps = 0

        private var wiggle: [Double] { still ? [0] : [0, -9, 8, -5, 0] }
        /// Bey is running on this one, so it comes in from the left instead.
        private var runs: Bool { name == "yalla" }

        var body: some View {
            if tappable {
                sticker
                    .phaseAnimator(wiggle, trigger: taps) { view, angle in
                        view.rotationEffect(.degrees(angle), anchor: .bottom)
                    } animation: { _ in .easeInOut(duration: 0.1) }
                    .onTapGesture { taps += 1 }
                    .sensoryFeedback(.impact, trigger: taps)
            } else {
                sticker
            }
        }

        private var sticker: some View {
            StickerImage(name, size: size)
                .scaleEffect(here || runs ? 1 : 0.6)
                .offset(x: here || !runs ? 0 : -size * 1.5)
                .opacity(here ? 1 : 0)
                .onAppear {
                    if still { here = true } else { withAnimation(.spring(response: 0.5, dampingFraction: runs ? 0.75 : 0.55)) { here = true } }
                }
        }
    }
}

/// A sticker, a sentence and something to do.
struct StickerState<Actions: View>: View {
    var sticker: String
    var title: String
    var text: String
    var actions: Actions
    @Environment(\.playful) private var playful

    init(_ sticker: String, title: String, text: String, @ViewBuilder actions: () -> Actions) {
        self.sticker = sticker
        self.title = title
        self.text = text
        self.actions = actions()
    }

    var body: some View {
        VStack(spacing: 14) {
            LiveSticker(name: sticker, size: playful ? 190 : 150)
            Text(title).font(playful ? .playfulHeading(28) : .title2.bold()).accessibilityAddTraits(.isHeader)
            Text(text).foregroundStyle(.secondary)
            VStack(spacing: 10) { actions }.padding(.top, 8)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }
}

/// One scrolling page in this look.
struct PlayfulPage<Content: View>: View {
    var content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content }.padding(18).frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .playfulStyle()
    }
}

extension View {
    /// Page background, type and the look of the parts on it.
    func playfulStyle() -> some View {
        font(.playful(17, .body)).foregroundStyle(Color.playfulInk).background(Color.playfulPaper.ignoresSafeArea()).playful()
    }

    func panel() -> some View {
        padding(18).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.playfulPanel))
    }
}

struct PlayfulButton: ButtonStyle {
    var look: BigButton.Look
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.playful(17, .body, bold: true))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(look == .soft ? Color.playfulInk : Color.white)
            .tint(look == .soft ? Color.playfulInk : Color.white)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(look == .soft ? Color.playfulPanel : look == .dark ? Color.navy : Color.playfulBlue))
            .opacity(!isEnabled ? 0.45 : configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// A labelled text field.
struct PlayfulField: View {
    var label: String
    @Binding var text: String
    var type: UITextContentType?

    init(_ label: String, _ text: Binding<String>, _ type: UITextContentType? = nil) {
        self.label = label
        _text = text
        self.type = type
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.playful(15, .subheadline))
            TextField("", text: $text).textContentType(type).textFieldStyle(.roundedBorder).accessibilityLabel(label)
        }
    }
}

/// A line as a yellow SIM card: what is left, until when, and the one thing it needs now.
struct SimCard<Action: View>: View {
    var line: Line
    /// Opens the line's own page. Without it the card is only something to read.
    var open: (() -> Void)?
    var action: Action

    init(line: Line, open: (() -> Void)? = nil, @ViewBuilder action: () -> Action) {
        self.line = line
        self.open = open
        self.action = action()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let open {
                Button(action: open) { reading.contentShape(Rectangle()) }.buttonStyle(.plain)
            } else {
                reading
            }
            action
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .font(.playful(17, .body))
        .foregroundStyle(Color.navy)
        .background(SimShape(notch: 40, radius: 24, bend: 2).fill(Color.playfulYellow).flipsForRightToLeftLayoutDirection(true))
        .playful()
    }

    private var reading: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(line.title).font(.playful(17, .body, bold: true)).environment(\.layoutDirection, .leftToRight).padding(.trailing, 36)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(line.headline.big).font(.playfulHeading(line.headline.isNumber ? 46 : 30, relativeTo: .largeTitle))
                        .minimumScaleFactor(0.6).lineLimit(line.headline.isNumber ? 1 : 2).contentTransition(.numericText())
                    Text(line.headline.small)
                }
                Spacer(minLength: 8)
                LiveSticker(name: line.sticker, size: 104, tappable: open == nil)
            }
            if line.status == .active, line.limitMb != nil, line.isMeasured {
                ProgressView(value: 1 - line.usedShare).tint(.navy)
                    .accessibilityLabel(L("{n}% used", ["n": String(Int((line.usedShare * 100).rounded()))]))
            }
            HStack {
                if let plan = line.planName, L(plan) != line.title { Text(L(plan)) } else { Text(line.isEsim ? L("eSIM") : L("SIM card")) }
                Spacer(minLength: 8)
                if let end = line.endText { Text(end) }
            }
            .font(.playful(15, .subheadline))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.smooth(duration: 0.6), value: line)
        .accessibilityElement(children: .combine)
    }
}

/// The moment a line starts working.
struct LineIsOnView: View {
    var line: Line
    @Environment(\.dismiss) private var dismiss
    @State private var shown = false

    var body: some View {
        PlayfulPage {
            StickerState("full-bars", title: L("Your line is on"), text: L("{line} is switched on and ready to use.", ["line": line.title])) {
                Button(L("Done")) { dismiss() }.buttonStyle(BigButton())
            }
        }
        .presentationDetents([.height(480), .large])
        .onAppear { shown = true }
        .sensoryFeedback(.success, trigger: shown)
    }
}

extension Line {
    /// The sticker that says how the line is doing.
    var sticker: String {
        switch health() {
        case .ready: return "hello"
        case .switching: return "typing"
        case .good: return "full-bars"
        case .endsSoon: return "yalla"
        case .low: return "one-percent"
        case .empty, .ended: return "no-signal"
        case .blocked: return "do-not-disturb"
        }
    }
}
