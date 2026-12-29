import SwiftUI
import WebKit

struct MuseWebView: UIViewRepresentable {
    let slot: AccountSlot
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WKWebsiteDataStore(forIdentifier: slot.id)
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        webView.load(URLRequest(url: URL(string: "https://muse.ai")!))
        return webView
    }
    func updateUIView(_ webView: WKWebView, context: Context) {}
}
