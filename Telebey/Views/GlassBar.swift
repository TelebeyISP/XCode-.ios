import SwiftUI

extension Store.Tab: CaseIterable {
    static let allCases: [Store.Tab] = [.data, .plans, .shop, .orders]

    var title: String {
        switch self {
        case .data: return L("My data")
        case .plans: return L("Plans")
        case .shop: return L("Shop")
        case .orders: return L("Orders")
        }
    }

    /// iOS fills these in by itself where its own tab bar needs that.
    var icon: String {
        switch self {
        case .data: return "chart.pie"
        case .plans: return "simcard"
        case .shop: return "bag"
        case .orders: return "shippingbox"
        }
    }
}

/// iOS 26 draws the tab bar in Liquid Glass by itself. iOS 18 gets GlassBar, which looks close to it.
enum TabStyle {
    static var isBuiltIn: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }
    /// Room under a page so its end isn't hidden behind GlassBar.
    static var spaceBelow: CGFloat { isBuiltIn ? 0 : 84 }
}

struct GlassBar: View {
    @Binding var tab: Store.Tab
    @Namespace private var bubble

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Store.Tab.allCases, id: \.self) { item in
                Button {
                    withAnimation(.smooth(duration: 0.3)) { tab = item }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item == tab ? "\(item.icon).fill" : item.icon).font(.system(size: 19, weight: .medium)).frame(height: 24)
                        Text(item.title).font(.system(size: 11, weight: item == tab ? .semibold : .medium)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(item == tab ? Color.deep : Color.secondary)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background { if item == tab { Capsule().fill(Color.deep.opacity(0.1)).matchedGeometryEffect(id: "bubble", in: bubble) } }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item == tab ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(.ultraThinMaterial))
        .overlay(Capsule().stroke(LinearGradient(colors: [.white.opacity(0.8), .white.opacity(0.15), .white.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
        .shadow(color: .black.opacity(0.12), radius: 20, y: 8)
        .sensoryFeedback(.selection, trigger: tab)
        .frame(maxWidth: 480)
        .padding(.horizontal, 18)
        .padding(.bottom, 2)
    }
}

extension View {
    /// Glass at the bottom on every iOS version.
    @ViewBuilder func glassTabs(_ tab: Binding<Store.Tab>) -> some View {
        if #available(iOS 26.0, *) {
            tabBarMinimizeBehavior(.onScrollDown)
        } else {
            overlay(alignment: .bottom) { GlassBar(tab: tab).ignoresSafeArea(.keyboard, edges: .bottom) }
        }
    }
}
