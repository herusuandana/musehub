import Foundation
import SwiftUI
import UIKit

private extension String {
    var workspaceTrimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

private struct WorkspaceRoom: Codable, Identifiable {
    var id = UUID()
    var name: String
    var division: String
}

private struct WorkspaceMessage: Codable, Identifiable {
    var id = UUID()
    var profileID: UUID
    var roomID: UUID
    var text: String
    var mentions: [UUID]
}

private struct WorkspacePoll: Codable, Identifiable {
    var id = UUID()
    var question: String
    var options: [String]
    var votes: [UUID: Int] = [:]
}

private struct WorkspaceRequest: Codable, Identifiable {
    enum Status: String, Codable { case pending, approved, denied }
    var id = UUID()
    var profileID: UUID
    var text: String
    var status: Status = .pending
}

struct WorkspaceStock: Codable, Identifiable {
    var id = UUID()
    var title: String
    var body: String
}

private struct WorkspaceSkill: Codable, Identifiable {
    var id = UUID()
    var name: String
    var ownerID: UUID
}

private struct WorkspaceSnapshot: Codable {
    var rooms: [WorkspaceRoom] = []
    var messages: [WorkspaceMessage] = []
    var polls: [WorkspacePoll] = []
    var requests: [WorkspaceRequest] = []
    var stock: [WorkspaceStock] = []
    var skills: [WorkspaceSkill] = []
    var automaticApproval = false
}

@MainActor
private final class WorkspaceStore: ObservableObject {
    @Published var snapshot: WorkspaceSnapshot { didSet { save() } }
    @Published var selectedProfile: UUID
    @Published var selectedRoom: UUID?
    @Published private(set) var storageFailed = false

    static let key = "musehub.localWorkspace.v1"

    init(slots: [AccountSlot]) {
        let raw = UserDefaults.standard.object(forKey: Self.key)
        let saved = (raw as? Data).flatMap { try? JSONDecoder().decode(WorkspaceSnapshot.self, from: $0) }
        let initial = saved ?? WorkspaceSnapshot()
        snapshot = initial
        selectedProfile = slots.first?.id ?? UUID()
        selectedRoom = initial.rooms.first?.id
        storageFailed = raw != nil && saved == nil
    }

    private func save() {
        guard !storageFailed else { return }
        do { UserDefaults.standard.set(try JSONEncoder().encode(snapshot), forKey: Self.key) }
        catch { storageFailed = true }
    }

    func addRoom(name: String, division: String) {
        let room = WorkspaceRoom(name: name, division: division)
        snapshot.rooms.append(room)
        selectedRoom = room.id
    }

    func post(_ text: String, roomID: UUID, slots: [AccountSlot]) {
        let mentions = slots.enumerated().compactMap { index, slot -> UUID? in
            let pattern = #"(?<![\p{L}\p{N}_@])@muse"# + String(index + 1) + #"(?![\p{L}\p{N}_])"#
            return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) == nil ? nil : slot.id
        }
        snapshot.messages.append(WorkspaceMessage(profileID: selectedProfile, roomID: roomID, text: text, mentions: mentions))
    }

    func vote(_ pollID: UUID, option: Int) {
        guard let index = snapshot.polls.firstIndex(where: { $0.id == pollID }) else { return }
        snapshot.polls[index].votes[selectedProfile] = option
    }

    func submitRequest(_ text: String) {
        var request = WorkspaceRequest(profileID: selectedProfile, text: text)
        if snapshot.automaticApproval { request.status = .approved }
        snapshot.requests.append(request)
    }

    func setStatus(_ status: WorkspaceRequest.Status, for request: WorkspaceRequest) {
        guard let index = snapshot.requests.firstIndex(where: { $0.id == request.id && $0.status == .pending }) else { return }
        snapshot.requests[index].status = status
    }

    func transfer(_ skill: WorkspaceSkill, to profileID: UUID) {
        guard let index = snapshot.skills.firstIndex(where: { $0.id == skill.id && $0.ownerID == selectedProfile }) else { return }
        snapshot.skills[index].ownerID = profileID
    }

    func copy(_ value: String) {
        UIPasteboard.general.setItems([["public.utf8-plain-text": value]], options: [.localOnly: true])
    }
}

@MainActor
struct WorkspaceView: View {
    static func stock() throws -> [WorkspaceStock] {
        guard let data = UserDefaults.standard.data(forKey: WorkspaceStore.key) else { return [] }
        return try JSONDecoder().decode(WorkspaceSnapshot.self, from: data).stock
    }

    let slots: [AccountSlot]
    @AppStorage("english") private var english = false
    @StateObject private var store: WorkspaceStore


    init(slots: [AccountSlot]) {
        self.slots = slots
        _store = StateObject(wrappedValue: WorkspaceStore(slots: slots))
    }

    private func text(_ id: String, _ en: String) -> String { english ? en : id }

    var body: some View {
        Group {
            if slots.count != 10 || Set(slots.map(\.id)).count != 10 {
                ContentUnavailableView(text("Diperlukan 10 profil Muse", "10 Muse profiles required"), systemImage: "person.3")
            } else if store.storageFailed {
                ContentUnavailableView(text("Penyimpanan lokal tidak tersedia", "Local storage unavailable"), systemImage: "externaldrive")
            } else {
                NavigationStack { overview }
            }
        }
        .preferredColorScheme(.light)
        .onChange(of: slots.map(\.id), initial: true) {
            if !slots.contains(where: { $0.id == store.selectedProfile }), let first = slots.first {
                store.selectedProfile = first.id
            }
        }
    }

    private var profilePicker: some View {
        Picker(text("Profil aktif", "Active profile"), selection: $store.selectedProfile) {
            ForEach(slots) { slot in Text(slot.name).tag(slot.id) }
        }
    }

    private var overview: some View {
        List {
            Section { profilePicker }
            Section {
                NavigationLink("Muse Talk") { talk }
                NavigationLink(text("Polling", "Polls")) { polls }
                NavigationLink(text("Permintaan izin", "Permissions")) { requests }
                NavigationLink(text("Stok konten dan skill", "Content and skills")) { resources }
            }
            Section(text("Ruang lokal", "Local rooms")) {
                ForEach(store.snapshot.rooms) { room in
                    VStack(alignment: .leading) {
                        Label(room.name, systemImage: "rectangle.3.group")
                        Text(room.division).font(.caption).foregroundStyle(.secondary)
                    }
                }
                AddRoomButton(english: english) { name, division in store.addRoom(name: name, division: division) }
            }
            Section(text("Divisi", "Divisions")) {
                let divisions = Array(Set(store.snapshot.rooms.map(\.division))).sorted()
                if divisions.isEmpty { Text(text("Belum ada divisi", "No divisions yet")).foregroundStyle(.secondary) }
                else { ForEach(divisions, id: \.self) { Text($0) } }
            }
            Section(text("Aktivitas profil", "Profile activity")) {
                ForEach(slots) { slot in
                    let messages = store.snapshot.messages.filter { $0.profileID == slot.id }.count
                    let requests = store.snapshot.requests.filter { $0.profileID == slot.id }.count
                    let votes = store.snapshot.polls.filter { $0.votes[slot.id] != nil }.count
                    let skills = store.snapshot.skills.filter { $0.ownerID == slot.id }.count
                    VStack(alignment: .leading) {
                        Text(slot.name).font(.headline)
                        Text("\(messages) \(text("pesan", "messages")) · \(requests) \(text("permintaan", "requests")) · \(votes) \(text("suara", "votes")) · \(skills) \(text("keahlian", "skills"))")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            Section { Text(text("Semua data ini hanya tersimpan di perangkat ini. Tidak ada pengguna jarak jauh atau sinkronisasi jaringan.", "All data stays on this device. There are no remote users or network sync."))
                .font(.footnote).foregroundStyle(.secondary) }
        }.navigationTitle(text("Ruang Kerja Muse", "Muse Workspace"))
    }

    private var talk: some View {
        TalkView(slots: slots, store: store, english: english)
    }

    private var polls: some View {
        PollView(slots: slots, store: store, english: english)
    }

    private var requests: some View {
        RequestView(slots: slots, store: store, english: english)
    }

    private var resources: some View {
        ResourceView(slots: slots, store: store, english: english)
    }
}

private struct AddRoomButton: View {
    let english: Bool
    let add: (String, String) -> Void
    @State private var showing = false
    @State private var name = ""
    @State private var division = ""
    var body: some View {
        Button(english ? "Add room" : "Tambah ruang", systemImage: "plus.circle") {
            name = ""
            division = ""
            showing = true
        }
            .sheet(isPresented: $showing) {
                NavigationStack {
                    Form {
                        TextField(english ? "Room name" : "Nama ruang", text: $name)
                        TextField(english ? "Division" : "Divisi", text: $division)
                    }.navigationTitle(english ? "New room" : "Ruang baru")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button(english ? "Cancel" : "Batal") { showing = false } }
                        ToolbarItem(placement: .confirmationAction) { Button(english ? "Save" : "Simpan") { add(name.workspaceTrimmed, division.workspaceTrimmed); showing = false }.disabled(name.workspaceTrimmed.isEmpty || division.workspaceTrimmed.isEmpty) }
                    }
                }
            }
    }
}

@MainActor
private struct TalkView: View {
    let slots: [AccountSlot]
    @ObservedObject var store: WorkspaceStore
    let english: Bool
    @State private var draft = ""
    private func text(_ id: String, _ en: String) -> String { english ? en : id }
    var body: some View {
        List {
            if let roomID = store.selectedRoom {
                Section {
                    Picker(text("Ruang", "Room"), selection: $store.selectedRoom) { ForEach(store.snapshot.rooms) { room in Text("\(room.division) / \(room.name)").tag(Optional(room.id)) } }
                    TextField(text("Tulis pesan", "Write a message"), text: $draft, axis: .vertical)
                    Menu(text("Sisipkan @sebutan", "Insert @mention")) {
                        ForEach(slots.indices, id: \.self) { index in
                            let handle = "@muse\(index + 1)"
                            Button("\(slots[index].name) (\(handle))") {
                                if let last = draft.last, !last.isWhitespace { draft += " " }
                                draft += handle + " "
                            }
                        }
                    }
                    Button(text("Kirim", "Post"), systemImage: "arrow.up.circle.fill") { store.post(draft.workspaceTrimmed, roomID: roomID, slots: slots); draft = "" }.disabled(draft.workspaceTrimmed.isEmpty)
                } header: { Text(text("Talk lokal", "Local Talk")) }
                Section(text("Pesan", "Messages")) {
                    ForEach(store.snapshot.messages.reversed().filter { $0.roomID == roomID }) { message in
                        VStack(alignment: .leading) {
                            Text(slots.first { $0.id == message.profileID }?.name ?? text("Profil lama", "Former profile"))
                                .font(.headline).foregroundStyle(.tint)
                            Text(message.text)
                            let names = message.mentions.compactMap { id in slots.first { $0.id == id }?.name }
                            if !names.isEmpty {
                                Text(names.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } else { ContentUnavailableView(text("Buat ruang terlebih dahulu", "Create a room first"), systemImage: "bubble.left") }
        }
        .navigationTitle("Talk")
        .onChange(of: store.selectedRoom) { draft = "" }
        .onChange(of: store.selectedProfile) { draft = "" }
    }
}

@MainActor
private struct PollView: View {
    let slots: [AccountSlot]
    @ObservedObject var store: WorkspaceStore
    let english: Bool
    @State private var question = ""
    @State private var options = ["", ""]
    private func text(_ id: String, _ en: String) -> String { english ? en : id }
    var body: some View {
        List {
            Section(text("Polling baru", "New poll")) {
                TextField(text("Pertanyaan", "Question"), text: $question)
                ForEach(options.indices, id: \.self) { index in TextField("\(text("Opsi", "Option")) \(index + 1)", text: $options[index]) }
                Button(text("Tambah opsi", "Add option"), systemImage: "plus") { options.append("") }
                let choices = options.map(\.workspaceTrimmed).filter { !$0.isEmpty }
                Button(text("Buat polling", "Create poll")) {
                    store.snapshot.polls.append(WorkspacePoll(question: question.workspaceTrimmed, options: choices))
                    question = ""
                    options = ["", ""]
                }
                .disabled(question.workspaceTrimmed.isEmpty || choices.count < 2 || Set(choices.map { $0.lowercased() }).count != choices.count)
            }
            ForEach(Array(store.snapshot.polls.reversed())) { poll in
                Section(poll.question) {
                    ForEach(poll.options.indices, id: \.self) { index in
                        let count = slots.filter { poll.votes[$0.id] == index }.count
                        let selected = poll.votes[store.selectedProfile] == index
                        Button { store.vote(poll.id, option: index) } label: {
                            Label("\(poll.options[index]) (\(count))", systemImage: selected ? "checkmark.circle.fill" : "circle")
                        }
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }.navigationTitle(text("Polling Lokal", "Local Polls"))
    }
}

@MainActor
private struct RequestView: View {
    let slots: [AccountSlot]
    @ObservedObject var store: WorkspaceStore
    let english: Bool
    @State private var draft = ""
    private func text(_ id: String, _ en: String) -> String { english ? en : id }
    var body: some View {
        List {
            Section {
                Toggle(text("Setujui otomatis", "Auto-approve"), isOn: $store.snapshot.automaticApproval)
            } header: {
                Text(text("Aturan lokal", "Local rules"))
            } footer: {
                Text(text("Hanya permintaan lokal baru. Tidak mengubah izin Muse.ai.", "Only new local requests. Does not change Muse.ai permissions."))
            }
            Section(text("Kirim permintaan izin", "Submit a permission request")) { TextField(text("Izin yang diminta", "Permission requested"), text: $draft); Button(text("Kirim", "Submit")) { store.submitRequest(draft.workspaceTrimmed); draft = "" }.disabled(draft.workspaceTrimmed.isEmpty) }
            ForEach(Array(store.snapshot.requests.reversed())) { request in
                Section {
                    Text(request.text)
                    switch request.status {
                    case .pending: Text(text("Menunggu", "Pending")).foregroundStyle(.secondary)
                    case .approved: Text(text("Disetujui", "Approved")).foregroundStyle(.secondary)
                    case .denied: Text(text("Ditolak", "Denied")).foregroundStyle(.secondary)
                    }
                    if request.status == .pending {
                        Button(text("Setujui", "Approve")) { store.setStatus(.approved, for: request) }
                        Button(text("Tolak", "Deny"), role: .destructive) { store.setStatus(.denied, for: request) }
                    }
                } header: {
                    Text(slots.first { $0.id == request.profileID }?.name ?? text("Profil lama", "Former profile"))
                }
            }
        }.navigationTitle(text("Izin Lokal", "Local Permissions"))
    }
}

@MainActor
private struct ResourceView: View {
    let slots: [AccountSlot]
    @ObservedObject var store: WorkspaceStore
    let english: Bool
    @State private var title = ""
    @State private var content = ""
    @State private var skillName = ""
    private func text(_ id: String, _ en: String) -> String { english ? en : id }
    var body: some View {
        List {
            Section(text("Stok konten", "Content stock")) {
                ForEach(store.snapshot.stock) { item in VStack(alignment: .leading) { Text(item.title).font(.headline); Text(item.body).lineLimit(3); Button(text("Salin", "Copy"), systemImage: "doc.on.doc") { store.copy(item.body) }.buttonStyle(.bordered) } }.onDelete { store.snapshot.stock.remove(atOffsets: $0) }
                TextField(text("Judul", "Title"), text: $title); TextField(text("Isi", "Content"), text: $content, axis: .vertical)
                Button(text("Simpan konten", "Save content")) { store.snapshot.stock.append(WorkspaceStock(title: title.workspaceTrimmed, body: content)); title = ""; content = "" }.disabled(title.workspaceTrimmed.isEmpty || content.workspaceTrimmed.isEmpty)
            }
            Section(text("Keahlian profil aktif", "Active profile skills")) {
                ForEach(store.snapshot.skills.filter { $0.ownerID == store.selectedProfile }) { skill in VStack(alignment: .leading) { Text(skill.name).font(.headline); Menu(text("Pindahkan ke profil", "Transfer to profile")) { ForEach(slots.filter { $0.id != store.selectedProfile }) { slot in Button(slot.name) { store.transfer(skill, to: slot.id) } } } } }
                TextField(text("Nama keahlian", "Skill name"), text: $skillName)
                Button(text("Tambah keahlian", "Add skill")) { store.snapshot.skills.append(WorkspaceSkill(name: skillName.workspaceTrimmed, ownerID: store.selectedProfile)); skillName = "" }.disabled(skillName.workspaceTrimmed.isEmpty)
            }
        }.navigationTitle(text("Sumber", "Resources"))
    }
}
