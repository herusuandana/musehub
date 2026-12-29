import SwiftUI
import UIKit
import WebKit

struct RootView: View {
    @EnvironmentObject private var store: AccountStore
    @Environment(\.scenePhase) private var phase
    @State private var setupProfile: AccountSlot?

    var body: some View {
        NavigationStack {
            Group {
                if let id = store.selected,
                   let page = store.browsers[id],
                   let slot = store.slots.first(where: { $0.id == id }) {
                    MuseWebView(page: page)
                        .id(id)
                        .navigationTitle(slot.name)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button("Daftar akun", systemImage: "person.2") {
                                    page.pauseAllMediaPlayback(completionHandler: nil)
                                    store.selected = nil
                                }
                            }
                            ToolbarItemGroup(placement: .topBarTrailing) {
                                if store.loading.contains(id) { ProgressView() }
                                Menu("Sesi", systemImage: "ellipsis.circle") {
                                    ForEach(store.slots) { account in
                                        Button(account.name, systemImage: account.id == id ? "checkmark" : "person") {
                                            _ = store.open(account.id)
                                        }
                                    }
                                    Divider()
                                    Button("Muat ulang", systemImage: "arrow.clockwise") { page.reload() }
                                    Button("Tutup sesi", systemImage: "xmark") { store.close(id) }
                                }
                            }
                        }
                } else {
                    accountList.navigationTitle("Akun Muse")
                }
            }

            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Tambah akun Muse", systemImage: "person.badge.plus") {
                        setupProfile = AccountSlot(id: UUID(), name: "")
                    }
                    .disabled(store.unavailable)
                }
            }
            .sheet(item: $setupProfile) { profile in
                ProfileSetup(profile: profile) { saved, page in
                    guard store.update({ $0.confirm(saved) }) else { return }
                    _ = store.open(saved.id, existing: page)
                    setupProfile = nil
                }
                .environmentObject(store)
            }
            .alert("MuseHub", isPresented: Binding(
                get: { store.issue != nil },
                set: { if !$0 { store.issue = nil } }
            )) { Button("OK") {} } message: { Text(store.issue ?? "") }
        }
        .onChange(of: phase) { _, state in
            if state == .background {
                for page in store.browsers.values { page.pauseAllMediaPlayback(completionHandler: nil) }
            }
        }
    }

    private var accountList: some View {
        List {
            Section {
                if store.slots.isEmpty {
                    ContentUnavailableView(
                        "Belum ada akun Muse",
                        systemImage: "person.crop.circle.badge.plus",
                        description: Text("Tambahkan akun Muse untuk membuat sesi login terpisah.")
                    )
                } else {
                    ForEach(store.slots) { slot in
                        Button { _ = store.open(slot.id) } label: {
                            HStack(spacing: 12) {
                                avatar(for: slot)
                                VStack(alignment: .leading) {
                                    Text(slot.name).font(.headline)
                                    Text(store.browsers[slot.id] == nil ? "Buka sesi" : "Sesi siap dilanjutkan")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions {
                            Button("Arsipkan", systemImage: "archivebox") { store.archive(slot.id) }
                                .tint(.orange)
                        }
                    }
                }
            } header: {
                Text("Sesi login Muse")
            } footer: {
                Text("Setiap akun memakai penyimpanan web terisolasi. Login tetap tersimpan saat sesi lain dibuka.")
            }

            if !store.profiles.archived.isEmpty {
                Section("Sesi yang diarsipkan") {
                    ForEach(store.profiles.archived) { slot in
                        Button(slot.name) { setupProfile = slot }
                    }
                }
            }
        }

    }

    @ViewBuilder
    private func avatar(for slot: AccountSlot) -> some View {
        if let data = slot.agentPhoto, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: 42, height: 42).clipShape(Circle())
        } else {
            Image(systemName: slot.avatar).font(.title).foregroundStyle(.tint)
                .frame(width: 42, height: 42)
        }
    }
}
