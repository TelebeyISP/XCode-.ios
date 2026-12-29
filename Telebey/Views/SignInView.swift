import SwiftUI

/// Signing in starts by itself. With AUTHENTIC on this iPhone it opens there, otherwise there is a code to scan with the phone that has it.
struct SignInView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var request: API.SignInRequest?
    @State private var onThisPhone = false
    @State private var scanned = false
    @State private var problem: String?
    /// Goes up to start again.
    @State private var attempt = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                if let problem {
                    ContentUnavailableView {
                        Label(L("You’re not signed in yet"), systemImage: "person.crop.circle.badge.exclamationmark")
                    } description: {
                        Text(problem)
                    } actions: {
                        Button(L("Try again")) { attempt += 1 }.buttonStyle(BigButton())
                    }
                } else if let request {
                    VStack(spacing: 24) { approve(request) }.multilineTextAlignment(.center).padding(24).frame(maxWidth: 480).frame(maxWidth: .infinity)
                } else {
                    Waiting()
                }
            }
            .navigationTitle(L("Sign in"))
            .navigationBarTitleDisplayMode(.inline)
        }
        // It can open over a page in the playful look.
        .playful(false)
        .presentationDragIndicator(.visible)
        .task(id: attempt) { await signIn() }
        .onChange(of: phase) { _, now in
            // They installed AUTHENTIC in the meantime.
            if now == .active, request != nil, !onThisPhone, !scanned, AuthenticApp.isInstalled { attempt += 1 }
        }
    }

    @ViewBuilder private func approve(_ request: API.SignInRequest) -> some View {
        if onThisPhone {
            Image(systemName: "checkmark.shield").font(.system(size: 56)).foregroundStyle(.tint).accessibilityHidden(true)
            Text(L("Approve it in AUTHENTIC")).font(.title2.bold())
        } else {
            Text(L("Scan this with the AUTHENTIC app")).font(.title2.bold())
            // White in the dark too, so it can be scanned.
            SvgPicture(svg: request.qrSvg).frame(width: 220, height: 220).padding(14).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white))
                .accessibilityLabel(L("Sign-in code to scan"))
        }
        VStack(spacing: 8) {
            Text(L("Only approve it if AUTHENTIC shows this code:")).foregroundStyle(.secondary)
            Text(verbatim: "\u{2066}\(request.displayCode)\u{2069}").font(.system(.largeTitle, design: .monospaced, weight: .semibold))
        }
        if scanned { Label(L("Now approve it in AUTHENTIC."), systemImage: "checkmark.circle.fill") } else { ProgressView().accessibilityLabel(L("One moment")) }
        if onThisPhone {
            Button(L("Open AUTHENTIC again")) { Task { _ = await AuthenticApp.open(request.appLink) } }.buttonStyle(BigButton())
        } else {
            Text(L("AUTHENTIC isn’t on this iPhone. Use the phone that has it, or install it here and come back.")).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func signIn() async {
        problem = nil
        onThisPhone = AuthenticApp.isInstalled
        do {
            // A code lasts two minutes. While this page is open, a new one comes by itself.
            for _ in 0..<4 {
                request = nil
                scanned = false
                let fresh = try await store.api.startSignIn(onThisPhone: onThisPhone)
                request = fresh
                if onThisPhone, !(await AuthenticApp.open(fresh.appLink)) {
                    onThisPhone = false
                    continue
                }
                switch try await answer() {
                case .approved:
                    // On its own, because the page that opened this one goes away as soon as the account shows.
                    await Task { await store.signedIn() }.value
                    return dismiss()
                case .rejected:
                    problem = L("The sign-in was rejected in AUTHENTIC.")
                    return
                default:
                    if onThisPhone { break }
                    continue
                }
                break
            }
            problem = L("The code expired. Start again.")
        } catch is CancellationError {
        } catch {
            problem = error.localizedDescription
        }
    }

    /// Asks until AUTHENTIC has an answer. The server says when the code has expired, so a wrong clock on the phone doesn't matter.
    private func answer() async throws -> API.SignInStatus {
        for _ in 0..<200 {
            try await Task.sleep(nanoseconds: 1_500_000_000)
            guard let status = try? await store.api.signInStatus() else { continue }
            if status == .claimed { scanned = true }
            if status != .pending, status != .claimed { return status }
        }
        return .expired
    }
}
