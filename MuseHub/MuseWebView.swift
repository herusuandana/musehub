import SwiftUI
import WebKit
import UIKit

struct MuseWebView: UIViewRepresentable {
    let page: WKWebView
    @Environment(\.scenePhase) private var phase
    func makeUIView(context: Context) -> WKWebView { page }
    func updateUIView(_ view: WKWebView, context: Context) {
        assert(view === page, "Slot tidak cocok dengan sesi browser")
        if phase == .background { page.pauseAllMediaPlayback(completionHandler: nil) }
    }
}

struct ProfileSetup: View {
    @EnvironmentObject private var store: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State var profile: AccountSlot
    @State private var page: WKWebView?
    @State private var note: String?
    @State private var confirmed = false
    let save: (AccountSlot, WKWebView) -> Void

    var body: some View {
        NavigationStack {
            VStack {
                if let page {
                    MuseWebView(page: page)
                    TextField("Nama akun", text: $profile.name)
                        .textFieldStyle(.roundedBorder).padding(.horizontal)
                    Toggle("Saya sudah masuk ke akun ini", isOn: $confirmed).padding(.horizontal)
                }
                if let note { Text(note).font(.footnote).padding(.horizontal) }
            }
            .navigationTitle("Masuk ke Muse").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        guard let page, let url = page.url, url.scheme == "https", ["muse.ai", "www.muse.ai"].contains(url.host ?? ""), !page.isLoading else {
                            note = "Kembali ke Muse setelah login."
                            return
                        }
                        profile.name = profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        save(profile, page)
                    }.disabled(!confirmed || profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                guard page == nil else { return }
                do { page = try store.makePage(profile.id) } catch { note = error.localizedDescription }
            }
        }
    }
}
