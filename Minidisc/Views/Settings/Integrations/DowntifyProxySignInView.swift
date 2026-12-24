import SwiftUI
import WebKit

/// Umbrel owns this sign-in page. Passwords remain in the web view; only its
/// host-scoped session cookies are passed to the native API client.
struct DowntifyProxySignInView: View {
    let url: URL
    let onComplete: ([HTTPCookie]) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var webView = WKWebView(frame: .zero, configuration: {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        return configuration
    }())
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Browser(webView: webView, url: url)
                .navigationTitle("Umbrel")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            saving = true
                            Task {
                                let cookies = await webView.configuration.websiteDataStore.httpCookieStore.allCookies()
                                await onComplete(cookies)
                                dismiss()
                            }
                        }.disabled(saving)
                    }
                }
        }
    }

    private struct Browser: UIViewRepresentable {
        let webView: WKWebView
        let url: URL
        func makeUIView(context: Context) -> WKWebView {
            webView.load(URLRequest(url: url))
            return webView
        }
        func updateUIView(_ uiView: WKWebView, context: Context) {}
    }
}
