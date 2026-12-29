import SwiftUI
import WebKit

struct MuseWebView: UIViewRepresentable {
    let page: WKWebView
    func makeUIView(context: Context) -> WKWebView { page }
    func updateUIView(_ view: WKWebView, context: Context) {
        assert(view === page, "Slot tidak cocok dengan sesi browser")
    }
}
