import SwiftUI
import WebKit

struct PaymentPage: Identifiable {
    var url: URL
    var id: String { url.absoluteString }
}

/// The card payment page. It closes by itself when the payment page sends people back to Telebey.
struct PaymentView: View {
    var page: PaymentPage
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            WebPage(url: page.url, stopAt: store.api.base) {
                dismiss()
                Task { await store.refresh() }
            }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(page.url.host() ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Close")) {
                        dismiss()
                        Task { await store.refresh() }
                    }
                }
            }
        }
    }
}

struct WebPage: UIViewRepresentable {
    var url: URL
    var stopAt: URL
    var stopped: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let page: WebPage
        init(_ page: WebPage) { self.page = page }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url else { return .cancel }
            if action.targetFrame?.isMainFrame ?? true, url.host() == page.stopAt.host(), url.port == page.stopAt.port {
                page.stopped()
                return .cancel
            }
            if ["https", "about", "blob", "data"].contains(url.scheme ?? "") || url == page.url { return .allow }
            // A bank's own app, for confirming the payment.
            await UIApplication.shared.open(url)
            return .cancel
        }

        /// Links that want a new window open in this one.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            webView.load(action.request)
            return nil
        }
    }
}

/// Shows an SVG picture from the server, without letting it run scripts.
struct SvgPicture: UIViewRepresentable {
    var svg: String

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.isUserInteractionEnabled = false
        let picture = Data(svg.utf8).base64EncodedString()
        view.loadHTMLString("""
            <meta name="viewport" content="width=device-width"><style>body{margin:0;background:#fff}img{width:100vw;height:100vh;object-fit:contain}</style>\
            <img src="data:image/svg+xml;base64,\(picture)">
            """, baseURL: nil)
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}
}
