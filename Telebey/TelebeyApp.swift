import SwiftUI

@main
struct TelebeyApp: App {
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .task { await store.start() }
        }
        .backgroundTask(.appRefresh(Reminders.task)) { [api = store.api] in await Reminders.check(api) }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var phase
    @AppStorage(Appearance.setting) private var appearance = Appearance.auto
    @State private var locked = AppLock.isOn
    @State private var leftAt: Date?

    var body: some View {
        Group {
            // Taking the tabs away also closes any sheet, so nothing of the account stays visible.
            if locked, store.hasAccount { LockView { withAnimation(.easeOut(duration: 0.25)) { locked = false } } } else { tabs }
        }
        .tint(.deep)
        .preferredColorScheme(appearance.scheme)
        .onChange(of: phase) { _, now in
            if now == .background {
                leftAt = Date()
                if store.account == .signedIn { Reminders.planCheck() }
            }
            guard now == .active else { return }
            if AppLock.isOn, let leftAt, Date().timeIntervalSince(leftAt) > AppLock.grace { locked = true }
            leftAt = nil
            if store.account != .checking { Task { await store.refresh() } }
        }
        .onChange(of: store.hasAccount) { _, has in
            // Signing in just now already proved who it is.
            if !has { locked = false }
        }
    }

    @ViewBuilder private var tabs: some View {
        @Bindable var store = store
        TabView(selection: $store.tab) {
            tab(.data) { DataView() }
            tab(.plans) { PlansView() }
            tab(.shop) { ShopView() }
            tab(.orders) { OrdersView() }
        }
        .glassTabs($store.tab)
        .sheet(isPresented: $store.showsAccount) { AccountView() }
    }

    private func tab<Page: View>(_ tab: Store.Tab, @ViewBuilder page: () -> Page) -> some TabContent<Store.Tab> {
        Tab(tab.title, systemImage: tab.icon, value: tab, content: page)
    }
}
