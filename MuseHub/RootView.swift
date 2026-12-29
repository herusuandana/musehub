import SwiftUI
import WebKit
import Network

struct RootView: View {
    @AppStorage("english") private var english = false
    @AppStorage("theme") private var theme = "blue"
    @AppStorage("retainSessions") private var retainSessions = true
    @EnvironmentObject private var store: AccountStore
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var tab = 0
    private struct Draft: Identifiable {
        let id = UUID()
        var target: UUID? = nil
        var message = ""
    }
    @State private var compose: Draft?
    @Environment(\.scenePhase) private var phase
    @State private var setupProfile: AccountSlot?
    @State private var showIP = false

    var body: some View {
        TabView(selection: $tab) {
            accounts.tag(0).tabItem { Label(english ? "Accounts" : "Akun", systemImage: "person.3") }
            monitor.tag(1).tabItem { Label(english ? "Monitor" : "Monitor", systemImage: "chart.bar") }
            session.tag(2).tabItem { Label(english ? "Session" : "Sesi", systemImage: "rectangle.on.rectangle") }
            WorkspaceView(slots: store.slots, compose: { id, text in
                guard store.open(id, retainOthers: retainSessions) else { return }
                tab = 2
                compose = Draft(target: id, message: text)
            }).tag(4).tabItem { Label(english ? "Workspace" : "Ruang", systemImage: "bubble.left.and.bubble.right") }
            settings.tag(3).tabItem { Label(english ? "Settings" : "Pengaturan", systemImage: "gearshape") }
        }
        .tint(ThemePicker.accent(theme))
        .preferredColorScheme(.light)
        .sheet(item: $compose) { draft in
            BroadcastView(target: draft.target, message: draft.message)
        }
        .sheet(isPresented: $showIP) {
            if let id = store.selected, let page = store.browsers[id] { IPCheck(page: page) }
        }
        .onChange(of: phase) { _, state in
            if state == .background { for page in store.browsers.values { page.pauseAllMediaPlayback(completionHandler: nil) } }
        }
        .alert("MuseHub", isPresented: Binding(get: { store.issue != nil }, set: { if !$0 { store.issue = nil } })) { Button("OK") {} } message: { Text(store.issue ?? "") }
    }

    private var accounts: some View {
        NavigationStack {
            List {
                Section(english ? "Muse profiles" : "Profil Muse") {
                    if store.slots.isEmpty {
                        VStack(spacing: 14) {
                            Image(systemName: "person.crop.circle.badge.plus")
                                .font(.largeTitle).foregroundStyle(.tint).accessibilityHidden(true)
                            Text(english ? "No profiles yet" : "Belum ada profil").font(.title3.bold())
                            Text(english ? "Sign in to Muse, then save your profile." : "Masuk ke Muse, lalu simpan profil Anda.")
                                .foregroundStyle(.secondary)
                            Button { setupProfile = AccountSlot(id: UUID(), name: "") } label: {
                                Text(english ? "Add Muse account" : "Tambah akun Muse")
                                    .font(.headline).padding(.horizontal, 12).padding(.vertical, 6)
                            }
                            .buttonStyle(.borderedProminent).disabled(store.unavailable)
                        }
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 28)
                    }
                    ForEach(store.slots) { slot in
                        Button { if store.open(slot.id, retainOthers: retainSessions) { tab = 2 } } label: { profileRow(slot) }
                        .swipeActions { Button(english ? "Archive" : "Arsipkan") { store.archive(slot.id) }.tint(.orange) }
                    }
                }
                if !store.profiles.archived.isEmpty {
                    Section {
                        DisclosureGroup(english ? "Restore a previous session" : "Pulihkan sesi lama") {
                            ForEach(store.profiles.archived) { slot in
                                Button(slot.name) { setupProfile = slot }.disabled(store.slots.count >= 10)
                            }
                        }
                    } footer: { Text(english ? "Review each old session before saving it." : "Pilih sesi lama dan periksa loginnya sebelum menyimpan.") }

                }
            }.scrollContentBackground(.hidden).background(background).navigationTitle("MuseHub")
                .toolbar {
                    if !store.slots.isEmpty { ToolbarItem(placement: .topBarLeading) { addButton } }
                    if !store.browsers.isEmpty { ToolbarItem(placement: .topBarTrailing) { Button("Broadcast", systemImage: "megaphone.fill") { compose = Draft() } } }
                }
                .sheet(item: $setupProfile) { profile in
                    ProfileSetup(profile: profile) { saved, page in
                        guard store.update({ $0.confirm(saved) }) else { return }
                        _ = store.open(saved.id, retainOthers: retainSessions, existing: page)
                        setupProfile = nil
                    }
                    .environmentObject(store)
                }
        }
    }

    private func profileRow(_ slot: AccountSlot) -> some View {
        HStack(spacing: 14) {
            if let data = slot.agentPhoto, let photo = UIImage(data: data) {
                Image(uiImage: photo).resizable().scaledToFill().frame(width: 44, height: 44).clipShape(Circle())
            } else { Image(systemName: slot.avatar).font(.title).foregroundStyle(.tint) }
            VStack(alignment: .leading) {
                Text(slot.name).font(.headline).foregroundStyle(.primary)
                Text(store.loading.contains(slot.id) ? (english ? "Loading…" : "Memuat…") : store.browsers[slot.id] == nil ? (english ? "Open session" : "Buka sesi") : (english ? "Resume session" : "Lanjutkan sesi")).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(); Image(systemName: "chevron.right").foregroundStyle(.secondary)
        }.padding(.vertical, 5)
    }

    private var addButton: some View {
        Button(english ? "Add Muse account" : "Tambah akun Muse", systemImage: "person.badge.plus") {
            setupProfile = AccountSlot(id: UUID(), name: "")
        }.disabled(store.unavailable || store.slots.count >= 10)
    }

    private var monitor: some View {
        NavigationStack { List(store.slots) { slot in VStack(alignment: .leading) {
            LabeledContent(slot.name, value: english ? "Opened \(slot.visits) times" : "\(slot.visits) kali dibuka")
            if let usage = slot.usage {
                Text(usage.label).font(.headline).foregroundStyle(.tint)
                Text(usage.date, style: .relative).font(.caption)
            } else { Text(english ? "Balance not read yet" : "Kuota belum dibaca").foregroundStyle(.secondary) }
            Text(english ? "In Muse open Settings > General > Usage, then … > Read Muse usage." : "Di Muse buka Settings > General > Usage, lalu … > Baca kuota Muse.").font(.footnote)
        } }.scrollContentBackground(.hidden).background(background).navigationTitle(english ? "Monitor" : "Monitor") }
    }

    private var session: some View {
        NavigationStack {
            if let id = store.selected, let page = store.browsers[id], let slot = store.slots.first(where: { $0.id == id }) {
                MuseWebView(page: page).id(id).navigationTitle(slot.name).navigationBarTitleDisplayMode(.inline).toolbar {
                    if store.loading.contains(id) { ProgressView() }
                    Button("Broadcast", systemImage: "megaphone") { compose = Draft() }
                    Menu(english ? "Session" : "Sesi", systemImage: "ellipsis.circle") {
                        Button(english ? "Sync agent profile" : "Sinkronkan profil agen", systemImage: "person.crop.circle") { store.sync(id, page: page) }
                        Button(english ? "Reload" : "Muat ulang", systemImage: "arrow.clockwise") { page.reload() }
                        Button(english ? "Read Muse usage" : "Baca kuota Muse", systemImage: "gauge.with.dots.needle.67percent") { store.readUsage(for: id) }
                        Button(english ? "Check IP" : "Cek IP", systemImage: "network") { showIP = true }
                        Button(english ? "Close" : "Tutup", systemImage: "xmark") { store.close(id) }
                    }
                }
            } else { ZStack { background; ContentUnavailableView(english ? "Choose a profile" : "Pilih profil", systemImage: "person.crop.circle", description: Text(english ? "Your Muse session appears here." : "Sesi Muse tampil di sini.")) } }
        }
    }

    private var settings: some View {
        NavigationStack { Form {
            Picker("Bahasa / Language", selection: $english) { Text("Indonesia").tag(false); Text("English").tag(true) }
            ThemePicker()
            Toggle(english ? "Keep other sessions open" : "Pertahankan sesi lain", isOn: $retainSessions).onChange(of: retainSessions) { _, keep in if !keep { store.closeOthers() } }
            NavigationLink(english ? "Network and keys" : "Jaringan dan kunci") { NetworkSettings(slots: store.slots) }
            if let url = URL(string: "https://github.com/herusuandana/musehub/actions/workflows/iphone.yml") {
                Link(english ? "IPA updates" : "Pembaruan IPA", destination: url)
            }
            Section(english ? "Names and avatars" : "Nama dan avatar") {
                ForEach(store.slots) { slot in
                    HStack {
                        Picker("Avatar", selection: field(slot, \.avatar)) {
                            ForEach(["person.crop.circle.fill", "star.circle.fill", "moon.circle.fill", "heart.circle.fill"], id: \.self) { Image(systemName: $0).tag($0) }
                        }.labelsHidden().pickerStyle(.menu)
                        TextField(english ? "Name" : "Nama", text: field(slot, \.name))
                    }
                }
            }
        }.scrollContentBackground(.hidden).background(background).navigationTitle(english ? "Settings" : "Pengaturan") }
    }

    private func field(_ slot: AccountSlot, _ key: WritableKeyPath<AccountSlot, String>) -> Binding<String> {
        Binding(get: { slot[keyPath: key] }, set: { value in
            guard let i = store.slots.firstIndex(where: { $0.id == slot.id }) else { return }
            store.update { profiles in
                profiles.saved[i][keyPath: key] = value
                if key == \AccountSlot.avatar { profiles.saved[i].agentPhoto = nil }
            }
        })
    }

    private var background: some View { LinearGradient(colors: reduceTransparency ? [.white, Color(red: 0.91, green: 0.96, blue: 1)] : [.white, ThemePicker.accent(theme).opacity(0.08), .cyan.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea() }
}

struct BroadcastView: View {
    let target: UUID?
    private var recipients: [AccountSlot] { store.slots.filter { store.browsers[$0.id] != nil && (target == nil || $0.id == target) } }
    @AppStorage("english") private var english = false
    @EnvironmentObject private var store: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var message: String
    init(target: UUID?, message: String) {
        self.target = target
        _message = State(initialValue: message)
    }
    @State private var confirm = false
    @State private var stock: [WorkspaceStock] = []
    @State private var stockError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(english ? "Recipients" : "Penerima") {
                    if recipients.isEmpty { Text(english ? "Open a chat on each target account first." : "Buka chat pada setiap akun tujuan terlebih dahulu.") }
                    ForEach(recipients) { slot in
                        let i = slot.id
                        LabeledContent(slot.name, value: store.processing == i ? (english ? "Processing…" : "Memproses…") : store.results[i] ?? "")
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
                Button(english ? "Send to \(recipients.count) sessions" : "Kirim ke \(recipients.count) sesi") { confirm = true }
                    .disabled(recipients.isEmpty || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .confirmationDialog(english ? "Send to listed recipients?" : "Kirim ke penerima di atas?", isPresented: $confirm, titleVisibility: .visible) {
                        Button(english ? "Send" : "Kirim") { Task { await store.broadcast(message, to: Set(recipients.map(\.id))) } }
                    }
                if store.sending { ProgressView() }
                Button(english ? "Copy for manual paste" : "Salin untuk ditempel manual") {
                    UIPasteboard.general.setItems([["public.utf8-plain-text": message]], options: [.localOnly: true])
                }.disabled(message.isEmpty)
            }
            .navigationTitle(target == nil ? "Broadcast" : "Relay")
            .onAppear { store.results.removeAll() }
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
