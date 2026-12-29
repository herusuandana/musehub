import SwiftUI

struct ProjectEditor: View {
    @EnvironmentObject private var project: ProjectHubStore
    @EnvironmentObject private var accounts: AccountStore
    @AppStorage("english") private var en = false
    @AppStorage("team.lead") private var lead = ""
    let path: String
    var initial = ""
    @State private var text = ""
    @State private var history: [String] = []
    @State private var comparison: RemoteDocument?
    @State private var previous: String?
    @State private var publish = false
    @State private var applyBoard = false
    @State private var mediaTitle = ""
    @State private var mediaLink = ""
    private var file: ProjectFile? { project.data.files[path] }

    var body: some View {
        Form {
            Section(path) {
                if let sha = file?.sha { Text(String(sha.prefix(12))).font(.caption.monospaced()) }
                if file?.dirty == true { Label(en ? "Local draft" : "Draf lokal", systemImage: "pencil") }
                TextEditor(text: $text).font(.body.monospaced()).frame(minHeight: 180)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                Button(en ? "Save offline draft" : "Simpan draf offline") {
                    project.change { try $0.draft(path, text: text) }
                }.disabled(text.isEmpty || text == file?.text)
                Button(en ? "Download / compare" : "Unduh / bandingkan") {
                    project.remote { api in
                        let latest = try await api.fetch(path)
                        if !text.isEmpty && text != latest.text { comparison = latest }
                        else {
                            project.change { try $0.receive(path, text: latest.text, sha: latest.sha) }
                            text = latest.text
                        }
                    }
                }
                Button(en ? "Publish draft" : "Terbitkan draf") { publish = true }
                    .disabled(file?.dirty != true || text != file?.text)
                    .confirmationDialog(path, isPresented: $publish, titleVisibility: .visible) {
                        Button(en ? "Commit to main" : "Simpan ke main") { project.publish(path) }
                    } message: { Text(en ? "Review the entire text for secrets before sharing." : "Pastikan seluruh isi bebas rahasia sebelum dibagikan.") }
            }
            if let latest = comparison {
                Section(en ? "Current GitHub version" : "Versi GitHub saat ini") {
                    Text(latest.text).textSelection(.enabled)
                    Button(en ? "Replace local draft" : "Ganti draf lokal", role: .destructive) {
                        project.change { $0.files[path] = ProjectFile(text: latest.text, sha: latest.sha) }
                        text = latest.text
                        comparison = nil
                    }
                    Button(en ? "Keep editor as merged draft" : "Pakai isi editor sebagai hasil penggabungan") {
                        project.change { data in
                            data.files[path] = ProjectFile(text: latest.text, sha: latest.sha)
                            try data.draft(path, text: text)
                        }
                        comparison = nil
                    }
                }
            }
            if path == ProjectData.board { board }
            if path == ProjectData.media { media }
            Section(en ? "Revision history" : "Riwayat revisi") {
                Button(en ? "Load revisions" : "Muat revisi") {
                    project.remote { api in history = try await api.history(path) }
                }
                ForEach(history, id: \.self) { sha in
                    Button(String(sha.prefix(12))) {
                        project.remote { api in previous = try await api.fetch(path, ref: sha).text }
                    }
                }
                if let old = previous {
                    Text(old).textSelection(.enabled)
                    Button(en ? "Restore in editor" : "Pulihkan di editor") { text = old; previous = nil }
                }
            }
        }
        .navigationTitle("Dunia Piko").navigationBarTitleDisplayMode(.inline)
        .onAppear { text = file?.text ?? initial }
        .projectStatus(project)
    }

    private var board: some View {
        Section(en ? "Task progress" : "Progres tugas") {
            Button(en ? "Load iPhone tasks into editor" : "Isi editor dari tugas iPhone") {
                let open = accounts.slots.filter { $0.excluded != true && accounts.browsers[$0.id] != nil }
                let roster = open.filter { $0.id.uuidString == lead } + open.filter { $0.id.uuidString != lead }
                encode(SharedBoard(accounts.profiles.jobs, members: roster))
            }
            Button(en ? "Apply editor to iPhone" : "Terapkan isi editor ke iPhone") { applyBoard = true }
                .confirmationDialog(en ? "Replace local tasks?" : "Ganti tugas lokal?", isPresented: $applyBoard, titleVisibility: .visible) {
                    Button(en ? "Replace" : "Ganti", role: .destructive) {
                        do {
                            let jobs = try SharedBoard.decode(text).jobs
                            if accounts.update({ $0.jobs = jobs }) { project.message = en ? "Tasks updated" : "Tugas diperbarui" }
                        } catch { project.message = error.localizedDescription }
                    }
                }
        }
    }

    private var media: some View {
        Section("Google Drive") {
            if let manifest = try? JSONDecoder().decode(MediaIndex.self, from: Data(text.utf8)) {
                if let url = ProjectData.driveURL(manifest.folder) {
                    Link(en ? "Open project folder" : "Buka folder proyek", destination: url)
                    Button(en ? "Use this folder" : "Gunakan folder ini") { project.change { $0.folder = manifest.folder } }
                }
                ForEach(manifest.media.indices, id: \.self) { i in
                    if let url = ProjectData.driveURL(manifest.media[i].url) { Link(manifest.media[i].title, destination: url) }
                }
            }
            TextField(en ? "Asset name" : "Nama aset", text: $mediaTitle)
            TextField("https://drive.google.com/…", text: $mediaLink).textInputAutocapitalization(.never)
            Button(en ? "Add to editor" : "Tambahkan ke editor") {
                do {
                    var manifest = text.isEmpty ? MediaIndex() : try JSONDecoder().decode(MediaIndex.self, from: Data(text.utf8))
                    if !project.data.folder.isEmpty { manifest.folder = project.data.folder }
                    manifest.media.append(.init(title: mediaTitle, url: mediaLink))
                    encode(manifest)
                    mediaTitle = ""; mediaLink = ""
                } catch { project.message = error.localizedDescription }
            }.disabled(mediaTitle.isEmpty || ProjectData.driveURL(mediaLink) == nil)
        }
    }

    private func encode<T: Encodable>(_ value: T) {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            text = String(decoding: try encoder.encode(value), as: UTF8.self)
        } catch { project.message = error.localizedDescription }
    }
}
