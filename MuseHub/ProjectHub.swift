import SwiftUI

@MainActor
final class ProjectHubStore: ObservableObject {
    @Published private(set) var data = ProjectData()
    @Published private(set) var busy = false
    @Published var message: String?
    private(set) var blocked = false
    private let file = URL.applicationSupportDirectory.appendingPathComponent("dunia-piko.json")
    private let account = "project.dunia-piko.github"

    init() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: file.path) {
                data = try JSONDecoder().decode(ProjectData.self, from: Data(contentsOf: file))
            }
        } catch { blocked = true; message = error.localizedDescription }
    }

    func change(_ edit: (inout ProjectData) throws -> Void) {
        guard !blocked else { return }
        do {
            var next = data
            try edit(&next)
            try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
            data = next
        } catch { message = error.localizedDescription }
    }

    func credential(_ token: String?) {
        do {
            if let token { try Keychain.save(token, account: account) }
            else { try Keychain.delete(account: account) }
        } catch { message = error.localizedDescription }
    }

    func remote(_ operation: @escaping (ProjectRemote) async throws -> Void) {
        guard !busy, !blocked else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                guard let token = try Keychain.load(String.self, account: account), !token.isEmpty else { throw ProjectProblem.token }
                try await operation(ProjectRemote(token: token))
            } catch { message = error.localizedDescription }
        }
    }

    func publish(_ path: String) {
        guard let file = data.files[path], file.dirty else { return }
        remote { api in
            let sha = try await api.put(path, text: file.text, base: file.sha)
            self.change { data in
                let changed = data.files[path]?.text != file.text
                data.files[path]?.sha = sha
                data.files[path]?.dirty = changed
                if !data.index.contains(path) { data.index.append(path) }
            }
        }
    }
}

struct ProjectHubView: View {
    @EnvironmentObject private var project: ProjectHubStore
    @EnvironmentObject private var store: AccountStore
    @AppStorage("english") private var en = false
    @State private var token = ""
    @State private var folder = ""
    @State private var path = ""
    let compose: (UUID, String) -> Void

    var body: some View {
        Form {
            Section("Dunia Piko") {
                if let url = URL(string: "https://github.com/" + ProjectData.repo) { Link(ProjectData.repo, destination: url) }
                Text(en ? "Connect GitHub and Drive inside each Muse account. Select the documents each agent should read. No connector credentials are shared." : "Hubungkan GitHub dan Drive di setiap akun Muse. Pilih dokumen yang perlu dibaca masing-masing agen. Kredensial konektor tidak dibagikan.")
                    .font(.footnote)
                NavigationLink(en ? "Shared task board" : "Papan tugas bersama") { ProjectEditor(path: ProjectData.board) }
                ForEach(store.slots) { slot in
                    NavigationLink(slot.name) { AgentAccess(slot: slot, compose: compose) }
                }
            }
            Section("Google Drive") {
                TextField(en ? "Project folder URL" : "URL folder proyek", text: $folder)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button(en ? "Save folder" : "Simpan folder") {
                    project.change { data in
                        guard folder.isEmpty || (ProjectData.driveURL(folder)?.path.contains("/folders/") == true) else { throw ProjectProblem.invalid }
                        data.folder = folder
                    }
                }
                if let url = ProjectData.driveURL(project.data.folder) {
                    Link(en ? "Open folder" : "Buka folder", destination: url)
                }
                NavigationLink(en ? "Media index" : "Indeks media") { ProjectEditor(path: ProjectData.media) }
            }
            Section(en ? "Direct GitHub access (optional)" : "Akses GitHub langsung (opsional)") {
                SecureField("Fine-grained token", text: $token).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button(en ? "Save in Keychain" : "Simpan di Keychain") { project.credential(token); token = "" }.disabled(token.isEmpty)
                Button(en ? "Remove token" : "Hapus token", role: .destructive) { project.credential(nil); token = "" }
                Button(en ? "Refresh file list" : "Perbarui daftar file") {
                    project.remote { api in
                        let paths = try await api.list()
                        project.change { $0.index = paths; $0.refreshed = Date() }
                    }
                }
                if let date = project.data.refreshed { Text(date, style: .relative) }
                Text(en ? "Contents: read for downloads, write for publishing. Open a document and download to cache it offline." : "Contents: read untuk mengunduh, write untuk menerbitkan. Buka dan unduh dokumen untuk menyimpan salinan offline.").font(.caption)
            }
            Section(en ? "Documents and offline drafts" : "Dokumen dan draf offline") {
                NavigationLink(en ? "Import Markdown" : "Impor Markdown") {
                    ProjectImportView { imported in
                        project.change { data in
                            for (key, text) in imported {
                                guard ProjectRemote.allowed(key) else { throw ProjectProblem.invalid }
                                guard data.files[key] == nil else { throw ProjectProblem.duplicate }
                                try data.draft(key, text: text)
                            }
                        }
                    }.projectStatus(project)
                }
                TextField("episodes/EP04/brief.md", text: $path).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button(en ? "Reference existing GitHub file" : "Rujuk file yang sudah ada di GitHub") {
                    project.change { data in
                        guard ProjectRemote.allowed(path) else { throw ProjectProblem.invalid }
                        if !data.index.contains(path) { data.index.append(path) }
                    }
                }.disabled(path.isEmpty)
                Button(en ? "Create draft" : "Buat draf") {
                    project.change { data in
                        guard ProjectRemote.allowed(path) else { throw ProjectProblem.invalid }
                        guard !data.paths.contains(path) else { throw ProjectProblem.duplicate }
                        try data.draft(path, text: "")
                    }
                }.disabled(path.isEmpty)
                ForEach(project.data.paths, id: \.self) { key in
                    NavigationLink { ProjectEditor(path: key) } label: {
                        Label(key, systemImage: project.data.files[key].map { $0.dirty ? "pencil" : "checkmark.icloud" } ?? "icloud.and.arrow.down")
                    }
                }
            }
        }
        .navigationTitle("Project Hub")
        .onAppear { folder = project.data.folder }
        .projectStatus(project)
    }
}

private struct AgentAccess: View {
    @EnvironmentObject private var project: ProjectHubStore
    @AppStorage("english") private var en = false
    let slot: AccountSlot
    let compose: (UUID, String) -> Void
    private var access: ProjectAccess { project.data.access[slot.id] ?? ProjectAccess() }
    private func flag(_ key: WritableKeyPath<ProjectAccess, Bool>) -> Binding<Bool> {
        Binding(get: { access[keyPath: key] }, set: { value in
            project.change { $0.access[slot.id, default: ProjectAccess()][keyPath: key] = value }
        })
    }
    var body: some View {
        Form {
            Toggle(en ? "Include in project onboarding" : "Sertakan dalam onboarding proyek", isOn: flag(\.enabled))
            Toggle(en ? "Include Drive folder" : "Sertakan folder Drive", isOn: flag(\.drive))
            Toggle(en ? "Match skills to duties" : "Cocokkan skill dengan tugas", isOn: flag(\.roleSkills))
            Section(en ? "Files for this agent" : "File untuk agen ini") {
                ForEach(project.data.index, id: \.self) { path in
                    Toggle(path, isOn: Binding(get: { access.paths.contains(path) }, set: { enabled in
                        project.change { data in
                            var next = access
                            if enabled { next.paths.insert(path) } else { next.paths.remove(path) }
                            data.access[slot.id] = next
                        }
                    }))
                }
            }
            if access.enabled {
                let prompt = project.data.context(for: slot)
                Text(prompt).font(.footnote).textSelection(.enabled)
                Button(en ? "Review onboarding" : "Tinjau onboarding") { compose(slot.id, prompt) }
            }
        }.navigationTitle(slot.name).projectStatus(project)
    }
}

@MainActor extension View {
    func projectStatus(_ project: ProjectHubStore) -> some View {
        disabled(project.busy || project.blocked)
            .overlay { if project.busy { ProgressView() } }
            .alert("Project Hub", isPresented: Binding(get: { project.message != nil }, set: { if !$0 { project.message = nil } })) {
                Button("OK") { project.message = nil }
            } message: { Text(project.message ?? "") }
    }
}
