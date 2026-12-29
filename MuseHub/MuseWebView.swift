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
    @AppStorage("english") private var english = false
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
                    HStack {
                        if let data = profile.agentPhoto, let image = UIImage(data: data) {
                            Image(uiImage: image).resizable().scaledToFill().frame(width: 36, height: 36).clipShape(Circle())
                        }
                        TextField(english ? "Agent name" : "Nama agen", text: $profile.name).textFieldStyle(.roundedBorder)
                        Button(english ? "Read profile" : "Baca profil") {
                            AccountStore.identity(page) { identity in
                                if let identity {
                                    profile.name = identity.name
                                    profile.agentPhoto = identity.photo
                                    note = nil
                                } else { note = english ? "Open the agent profile or enter its name." : "Buka profil agen atau isi namanya sendiri." }
                            }
                        }
                    }.padding(.horizontal)
                    Toggle(english ? "I signed in to this account" : "Saya sudah masuk ke akun ini", isOn: $confirmed).padding(.horizontal)
                }
                if let note { Text(note).font(.footnote).padding(.horizontal) }
            }
            .navigationTitle(english ? "Sign in to Muse" : "Masuk ke Muse").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(english ? "Cancel" : "Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(english ? "Save" : "Simpan") {
                        guard let page, let url = page.url, url.scheme == "https", ["muse.ai", "www.muse.ai"].contains(url.host ?? ""), !page.isLoading else {
                            note = english ? "Return to Muse after signing in." : "Kembali ke Muse setelah login."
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
