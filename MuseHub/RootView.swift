import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            AccountListView().tabItem { Label("Akun", systemImage: "person.3") }
            MonitorView().tabItem { Label("Monitor", systemImage: "chart.bar.xaxis") }
            SessionView().tabItem { Label("Sesi", systemImage: "rectangle.on.rectangle") }
            SettingsView().tabItem { Label("Pengaturan", systemImage: "gearshape") }
        }.tint(.indigo)
    }
}

struct AccountListView: View {
    @EnvironmentObject private var store: AccountStore
    @State private var showBroadcast = false
    var body: some View {
        NavigationStack {
            List(store.slots) { slot in
                Button { store.activate(slot) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: slot.avatar).font(.title2).foregroundStyle(.indigo)
                        VStack(alignment: .leading) { Text(slot.name).font(.headline).foregroundStyle(.primary); Text(slot.isActive ? "Sedang bekerja" : "Belum aktif").font(.caption).foregroundStyle(slot.isActive ? .green : .secondary) }
                        Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                }.padding(.vertical, 5)
            }.navigationTitle("MuseHub")
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showBroadcast = true } label: { Image(systemName: "megaphone") } } }
                .sheet(isPresented: $showBroadcast) { BroadcastView() }
        }
    }
}

struct BroadcastView: View {
    @EnvironmentObject private var store: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var sent = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Pesan") { TextEditor(text: $store.broadcastText).frame(minHeight: 130) }
                Section { Text("Pesan akan dikirim ke semua slot aktif.").font(.footnote).foregroundStyle(.secondary) }
                if sent { Section { Label("Broadcast disiapkan", systemImage: "checkmark.circle.fill").foregroundStyle(.green) } }
            }.navigationTitle("Broadcast").toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Tutup") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Kirim") { sent = true }.disabled(store.broadcastText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
            }
        }
    }
}

struct MonitorView: View {
    @EnvironmentObject private var store: AccountStore
    var body: some View { NavigationStack { List(store.slots) { slot in HStack { Circle().fill(slot.isActive ? .green : .gray).frame(width: 10, height: 10); Text(slot.name); Spacer(); Text(slot.isActive ? "Aktif" : "Siaga").foregroundStyle(.secondary) } }.navigationTitle("Monitor") } }
}

struct SessionView: View {
    @EnvironmentObject private var store: AccountStore
    var body: some View {
        NavigationStack {
            if let slot = store.selectedSlot { MuseWebView(slot: slot).ignoresSafeArea(edges: .bottom).navigationTitle(slot.name).navigationBarTitleDisplayMode(.inline) }
            else { ContentUnavailableView("Belum ada sesi", systemImage: "rectangle.on.rectangle", description: Text("Pilih akun dari tab Akun untuk membuka sesi Muse.")).navigationTitle("Sesi") }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var store: AccountStore
    var body: some View { NavigationStack { Form { Section("Umum") { Picker("Bahasa", selection: $store.language) { Text("Indonesia").tag("Indonesia"); Text("English").tag("English") }; LabeledContent("Slot", value: "\(store.slots.count)") }; Section("Jaringan") { Label("VPN & Cek IP", systemImage: "network").foregroundStyle(.secondary); Label("Proxy", systemImage: "arrow.triangle.2.circlepath").foregroundStyle(.secondary) } }.navigationTitle("Pengaturan") } }
