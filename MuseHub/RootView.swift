import SwiftUI
import WebKit
import Network

struct RootView: View {
    @AppStorage("english") private var english = false
    @EnvironmentObject private var store: AccountStore
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var textSize
    private var row: AnyLayout {
        textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 14))
    }
    @AppStorage("theme") private var theme = "blue"
    @AppStorage("retainSessions") private var retainSessions = true
    @State private var tab = 0
    @State private var compose = false
    @State private var showIP = false

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                List {
                    Section(english ? "Muse profiles" : "Profil Muse") {
                        ForEach(store.slots.indices, id: \.self) { i in
                            let slot = store.slots[i]
                            Button {
                                if store.open(i, retainOthers: retainSessions) { tab = 2 }
                            } label: {
                                row {
                                    Image(systemName: slot.avatar).font(.title).foregroundStyle(.tint)
                                    VStack(alignment: .leading) {
                                        Text(slot.name).font(.headline).foregroundStyle(.primary)
                                        Text(store.loading.contains(i) ? (english ? "Loading…" : "Memuat…") :
                                            store.browsers[i] == nil ? (english ? "Open session" : "Buka sesi") :
                                            (english ? "Resume session" : "Lanjutkan sesi"))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    if !textSize.isAccessibilitySize {
                                        Spacer()
                                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                                    }
                                }.padding(.vertical, 4)
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .background(AppBackground(reduceTransparency: reduceTransparency))
                .navigationTitle("MuseHub")
                .safeAreaInset(edge: .bottom) {
                    broadcastButton.padding(.bottom, 8)
                }
            }.tabItem { Label(english ? "Accounts" : "Akun", systemImage: "person.3") }.tag(0)

            NavigationStack {
                List {
                    Section(english ? "Usage on this iPhone" : "Pemakaian di iPhone ini") {
                        ForEach(store.slots) { slot in
                            VStack(alignment: .leading) {
                                LabeledContent(slot.name, value: english ? "Opened \(slot.visits) times" : "\(slot.visits) kali dibuka")
                                if let last = slot.lastVisit {
                                    Text(last, style: .relative).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }.scrollContentBackground(.hidden)
                    .background(AppBackground(reduceTransparency: reduceTransparency))
                    .navigationTitle("Monitor")
            }.tabItem { Label("Monitor", systemImage: "chart.bar") }.tag(1)

            NavigationStack {
                if let i = store.selected, let page = store.browsers[i] {
                    MuseWebView(page: page).id(i)
                        .navigationTitle(store.slots[i].name).navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            if store.loading.contains(i) { ProgressView() }
                            Button("Broadcast", systemImage: "megaphone") { compose = true }
                            Menu(english ? "Session" : "Sesi", systemImage: "ellipsis.circle") {
                                Button(english ? "Reload" : "Muat ulang", systemImage: "arrow.clockwise") { page.reload() }
                                Button(english ? "Check IP via ipify" : "Cek IP via ipify", systemImage: "network") {
                                    showIP = true
                                }
                                Button(english ? "Close" : "Tutup", systemImage: "xmark") { store.close(i) }
                            }
                        }
                        .sheet(isPresented: $showIP) { IPCheck(page: page) }
                } else {
                    ZStack { AppBackground(reduceTransparency: reduceTransparency); ContentUnavailableView(english ? "Choose a profile in Accounts" : "Pilih profil di Akun", systemImage: "person.crop.circle", description: Text(english ? "Your Muse session will appear here." : "Sesi Muse akan tampil di sini.")) }
                }
            }.tabItem { Label(english ? "Session" : "Sesi", systemImage: "rectangle.on.rectangle") }.tag(2)

            WorkspaceView(slots: store.slots)
                .tabItem { Label(english ? "Workspace" : "Ruang", systemImage: "bubble.left.and.bubble.right") }.tag(4)

            NavigationStack {
                Form {
                    Picker("Bahasa / Language", selection: $english) {
                        Text("Indonesia").tag(false)
                        Text("English").tag(true)
                    }
                    ThemePicker()
                    Toggle(english ? "Keep other sessions open" : "Pertahankan sesi lain", isOn: $retainSessions)
                        .onChange(of: retainSessions) { _, keep in if !keep { store.closeOthers() } }
                    NavigationLink(english ? "Network and keys" : "Jaringan dan kunci") {
                        NetworkSettings(slots: store.slots)
                    }
                    if let url = URL(string: "https://github.com/herusuandana/musehub/actions/workflows/iphone.yml") {
                        Link(english ? "Get IPA updates on GitHub" : "Unduh pembaruan IPA di GitHub", destination: url)
                    }
                    Section(english ? "Names and avatars" : "Nama dan avatar") {
                        ForEach($store.slots) { $slot in
                            row {
                                Picker("Avatar", selection: $slot.avatar) {
                                    ForEach(["person.crop.circle.fill", "star.circle.fill", "moon.circle.fill", "heart.circle.fill"], id: \.self) { icon in
                                        Image(systemName: icon).tag(icon)
                                    }
                                }.labelsHidden().pickerStyle(.menu)
                                TextField(english ? "Account name" : "Nama akun", text: $slot.name)
                            }
                        }
                    }
                }.scrollContentBackground(.hidden)
                    .background(AppBackground(reduceTransparency: reduceTransparency))
                    .navigationTitle(english ? "Settings" : "Pengaturan")
            }.tabItem { Label(english ? "Settings" : "Pengaturan", systemImage: "gearshape") }.tag(3)
        }
        .tint(ThemePicker.accent(theme))
        .preferredColorScheme(.light)
        .sheet(isPresented: $compose) { BroadcastView().preferredColorScheme(.light) }
        .alert(english ? "Profile error" : "Penyimpanan profil", isPresented: Binding(get: { store.issue != nil }, set: { _ in store.issue = nil })) {
            Button("OK") {}
        } message: { Text(store.issue ?? "") }
    }

    @ViewBuilder private var broadcastButton: some View {
        let button = Button { compose = true } label: {
            Label("Broadcast", systemImage: "megaphone.fill")
                .font(.headline).padding(.horizontal, 20).frame(minHeight: 48)
        }
        if reduceTransparency {
            button.background(.white, in: Capsule()).overlay(Capsule().stroke(ThemePicker.accent(theme)))
        } else if #available(iOS 26, *) {
            button.glassEffect(.regular.interactive())
        } else {
            button.background(.regularMaterial, in: Capsule())
        }
    }
}

private struct AppBackground: View {
    let reduceTransparency: Bool

    var body: some View {
        LinearGradient(
            colors: reduceTransparency ? [.white, Color(red: 0.91, green: 0.96, blue: 1)] : [.white, Color.blue.opacity(0.08), Color.cyan.opacity(0.14)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}

struct BroadcastView: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage("english") private var english = false
    @EnvironmentObject private var store: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    @State private var confirm = false
    @State private var stock: [WorkspaceStock] = []
    @State private var stockError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(english ? "All open sessions" : "Semua sesi terbuka") {
                    if store.browsers.isEmpty { Text(english ? "Open a chat on each target account first." : "Buka chat pada setiap akun tujuan terlebih dahulu.") }
                    ForEach(store.browsers.keys.sorted(), id: \.self) { i in
                        LabeledContent(store.slots[i].name, value: store.processing == i ? (english ? "Processing…" : "Memproses…") : store.results[i] ?? "")
                    }
                }
                Section(english ? "Message" : "Pesan") { TextEditor(text: $message).frame(minHeight: 120) }
                if let stockError { Text(stockError).foregroundStyle(.red) }
                if !stock.isEmpty {
                    Menu(english ? "Insert saved content" : "Sisipkan stok konten") {
                        ForEach(stock) { item in
                            Button(item.title) { message += (message.isEmpty ? "" : "\n") + item.body }
                        }
                    }
                }
                Button(english ? "Send to \(store.browsers.count) sessions" : "Kirim ke \(store.browsers.count) sesi") { confirm = true }
                    .disabled(store.browsers.isEmpty || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .confirmationDialog(english ? "Send to all open sessions?" : "Kirim ke seluruh sesi terbuka?", isPresented: $confirm, titleVisibility: .visible) {
                        Button(english ? "Send" : "Kirim") { Task { await store.broadcast(message) } }
                    }
                if store.sending { ProgressView() }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground(reduceTransparency: reduceTransparency))
            .navigationTitle("Broadcast")
            .onAppear {
                do { stock = try WorkspaceView.stock() }
                catch { stockError = error.localizedDescription }
            }
            .toolbar { Button(english ? "Close" : "Tutup") { dismiss() } }
            .disabled(store.sending)
            .interactiveDismissDisabled(store.sending)
        }
    }
}

struct IPCheck: View {
    let page: WKWebView
    @AppStorage("english") private var english = false
    @Environment(\.dismiss) private var dismiss
    @State private var address: String?
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("IP") {
                    if let failure { Text(failure).foregroundStyle(.red) }
                    else if let address { Text(address).font(.title3.monospaced()).textSelection(.enabled) }
                    else { ProgressView() }
                }
            }
            .navigationTitle(english ? "IP check" : "Cek IP")
            .toolbar { Button(english ? "Close" : "Tutup") { dismiss() } }
            .task {
                let config = URLSessionConfiguration.ephemeral
                config.proxyConfigurations = page.configuration.websiteDataStore.proxyConfigurations
                config.timeoutIntervalForResource = 15
                let session = URLSession(configuration: config)
                defer { session.invalidateAndCancel() }
                do {
                    guard let url = URL(string: "https://api64.ipify.org/") else { throw URLError(.badURL) }
                    let (data, response) = try await session.data(from: url)
                    let ip = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard (response as? HTTPURLResponse)?.statusCode == 200, response.url == url,
                          IPv4Address(ip) != nil || IPv6Address(ip) != nil else { throw URLError(.badServerResponse) }
                    address = ip
                } catch { failure = error.localizedDescription }
            }
        }
    }
}
