import SwiftUI
import WebKit

struct RootView: View {
    @EnvironmentObject private var store: AccountStore
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var textSize
    private var row: AnyLayout {
        textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 14))
    }
    @State private var tab = 0
    @State private var compose = false

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                List {
                    Section("Profil Muse") {
                        ForEach(store.slots.indices, id: \.self) { i in
                            let slot = store.slots[i]
                            Button {
                                store.open(i)
                                tab = 2
                            } label: {
                                row {
                                    Image(systemName: slot.avatar).font(.title).foregroundStyle(.blue)
                                    VStack(alignment: .leading) {
                                        Text(slot.name).font(.headline).foregroundStyle(.primary)
                                        Text(store.browsers[i] == nil ? "Buka sesi" : "Lanjutkan sesi")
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
            }.tabItem { Label("Akun", systemImage: "person.3") }.tag(0)

            NavigationStack {
                List {
                    Section("Pemakaian di iPhone ini") {
                        ForEach(store.slots) { slot in
                            VStack(alignment: .leading) {
                                LabeledContent(slot.name, value: "\(slot.visits) kali dibuka")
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
                            Button("Muat ulang", systemImage: "arrow.clockwise") { page.reload() }
                            Button("Broadcast", systemImage: "megaphone") { compose = true }
                            Button("Tutup", systemImage: "xmark") { store.close(i) }
                        }
                } else {
                    ZStack { AppBackground(reduceTransparency: reduceTransparency); ContentUnavailableView("Pilih profil di Akun", systemImage: "person.crop.circle", description: Text("Sesi Muse akan tampil di sini.")) }
                }
            }.tabItem { Label("Sesi", systemImage: "rectangle.on.rectangle") }.tag(2)

            NavigationStack {
                Form {
                    Section("Nama dan avatar") {
                        ForEach($store.slots) { $slot in
                            row {
                                Picker("Avatar", selection: $slot.avatar) {
                                    ForEach(["person.crop.circle.fill", "star.circle.fill", "moon.circle.fill", "heart.circle.fill"], id: \.self) { icon in
                                        Image(systemName: icon).tag(icon)
                                    }
                                }.labelsHidden().pickerStyle(.menu)
                                TextField("Nama akun", text: $slot.name)
                            }
                        }
                    }
                }.scrollContentBackground(.hidden)
                    .background(AppBackground(reduceTransparency: reduceTransparency))
                    .navigationTitle("Pengaturan")
            }.tabItem { Label("Pengaturan", systemImage: "gearshape") }.tag(3)
        }
        .tint(.blue)
        .preferredColorScheme(.light)
        .sheet(isPresented: $compose) { BroadcastView().preferredColorScheme(.light) }
        .alert("Penyimpanan profil", isPresented: Binding(get: { store.issue != nil }, set: { _ in store.issue = nil })) {
            Button("OK") {}
        } message: { Text(store.issue ?? "") }
    }

    @ViewBuilder private var broadcastButton: some View {
        let button = Button { compose = true } label: {
            Label("Broadcast", systemImage: "megaphone.fill")
                .font(.headline).padding(.horizontal, 20).frame(minHeight: 48)
        }
        if reduceTransparency {
            button.background(.white, in: Capsule()).overlay(Capsule().stroke(.blue))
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
    @EnvironmentObject private var store: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    @State private var confirm = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Semua sesi terbuka") {
                    if store.browsers.isEmpty { Text("Buka chat pada setiap akun tujuan terlebih dahulu.") }
                    ForEach(store.browsers.keys.sorted(), id: \.self) { i in
                        LabeledContent(store.slots[i].name, value: store.results[i] ?? "")
                    }
                }
                Section("Pesan") { TextEditor(text: $message).frame(minHeight: 120) }
                Button("Kirim ke \(store.browsers.count) sesi") { confirm = true }
                    .disabled(store.browsers.isEmpty || message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .confirmationDialog("Kirim ke seluruh sesi terbuka?", isPresented: $confirm, titleVisibility: .visible) {
                        Button("Kirim") { Task { await store.broadcast(message) } }
                    }
                if store.sending { ProgressView() }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground(reduceTransparency: reduceTransparency))
            .navigationTitle("Broadcast")
            .toolbar { Button("Tutup") { dismiss() } }
            .disabled(store.sending)
            .interactiveDismissDisabled(store.sending)
        }
    }
}
