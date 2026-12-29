import Darwin
import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct ProjectImportView: View {
    private struct Draft: Identifiable {
        let id: String
        let contents: String
    }

    @AppStorage("english") private var english = false
    @State private var showingImporter = false
    @State private var drafts: [Draft] = []
    @State private var selectedPaths = Set<String>()
    @State private var failure: String?

    private let onImport: ([String: String]) -> Void

    init(onImport: @escaping ([String: String]) -> Void) {
        self.onImport = onImport
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(english ? "Import Markdown project" : "Impor proyek Markdown")
                .font(.title2.bold())

            Text(english
                 ? "Choose Markdown files or a folder, then select what to add to local drafts. Nothing is uploaded."
                 : "Pilih file Markdown atau folder, lalu pilih yang ingin ditambahkan ke draf lokal. Tidak ada file yang diunggah.")
                .foregroundStyle(.secondary)

            Button {
                failure = nil
                showingImporter = true
            } label: {
                Label(english ? "Choose files or folder" : "Pilih file atau folder", systemImage: "folder.badge.plus")
            }
            .buttonStyle(.borderedProminent)

            if drafts.isEmpty {
                ContentUnavailableView(
                    english ? "No files selected" : "Belum ada file dipilih",
                    systemImage: "doc.text",
                    description: Text(english ? "Select .md files or a project folder to preview them." : "Pilih file .md atau folder proyek untuk melihat pratinjau."))
            } else {
                List {
                    Section(english ? "Preview" : "Pratinjau") {
                        ForEach(drafts) { draft in
                            Toggle(isOn: selectionBinding(for: draft.id)) {
                                Text(draft.id)
                                    .font(.body.monospaced())
                                    .lineLimit(2)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)

                Button {
                    let imported = drafts.reduce(into: [String: String]()) { result, draft in
                        if selectedPaths.contains(draft.id) {
                            result[draft.id] = draft.contents
                        }
                    }
                    guard !imported.isEmpty else { return }
                    onImport(imported)
                    drafts.removeAll()
                    selectedPaths.removeAll()
                } label: {
                    Text(english ? "Add selected to local drafts" : "Tambah pilihan ke draf lokal")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedPaths.isEmpty)
            }

            if let failure {
                Label(failure, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .accessibilityLabel(failure)
            }
        }
        .padding()
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [UTType(filenameExtension: "md", conformingTo: .text) ?? .plainText, .folder],
            allowsMultipleSelection: true,
            onCompletion: handleSelection
        )
    }

    private func selectionBinding(for path: String) -> Binding<Bool> {
        Binding(
            get: { selectedPaths.contains(path) },
            set: { isSelected in
                if isSelected { selectedPaths.insert(path) }
                else { selectedPaths.remove(path) }
            })
    }

    private func handleSelection(_ result: Result<[URL], Error>) {
        drafts.removeAll()
        selectedPaths.removeAll()
        do {
            let imported = try Self.readSelection(try result.get())
            drafts = imported.map { Draft(id: $0.key, contents: $0.value) }.sorted { $0.id < $1.id }
            failure = nil
        } catch let error as ImportFailure {
            failure = english ? error.englishDescription : error.indonesianDescription
        } catch {
            failure = english ? "The selection could not be read." : "Pilihan tidak dapat dibaca."
        }
    }

    private static func readSelection(_ urls: [URL]) throws -> [String: String] {
        var documents = [String: String]()
        var totalBytes = 0

        for url in urls {
            guard url.isFileURL else { throw ImportFailure.unsafePath }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }

            let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isHiddenKey]
            let values = try url.resourceValues(forKeys: keys)
            guard values.isSymbolicLink != true else { throw ImportFailure.symlink }
            guard values.isHidden != true else { throw ImportFailure.hiddenFile }
            try validatePath(url.lastPathComponent)

            if values.isDirectory == true {
                var traversalFailed = false
                let enumerator = FileManager.default.enumerator(
                    at: url,
                    includingPropertiesForKeys: Array(keys),
                    errorHandler: { _, _ in
                        traversalFailed = true
                        return false
                    })
                guard let enumerator else { throw ImportFailure.readFailed }

                for case let child as URL in enumerator {
                    let childValues = try child.resourceValues(forKeys: keys)
                    guard childValues.isSymbolicLink != true else { throw ImportFailure.symlink }
                    guard childValues.isHidden != true else { throw ImportFailure.hiddenFile }
                    let relativePath = try relativePath(of: child, to: url)
                    try validatePath(relativePath)
                    if childValues.isDirectory != true {
                        guard child.pathExtension == "md" else { continue }
                        try add(child, as: relativePath, to: &documents, totalBytes: &totalBytes)
                    }
                }
                guard !traversalFailed else { throw ImportFailure.readFailed }
            } else {
                let relativePath = url.lastPathComponent
                guard url.pathExtension == "md" else { throw ImportFailure.markdownOnly }
                try add(url, as: relativePath, to: &documents, totalBytes: &totalBytes)
            }
        }

        guard !documents.isEmpty else { throw ImportFailure.noMarkdown }
        return documents
    }

    private static func add(_ url: URL, as path: String, to documents: inout [String: String], totalBytes: inout Int) throws {
        guard documents[path] == nil else { throw ImportFailure.duplicatePath }
        let descriptor = url.withUnsafeFileSystemRepresentation { path in
            path.map { Darwin.open($0, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC) } ?? -1
        }
        guard descriptor >= 0 else { throw ImportFailure.readFailed }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { throw ImportFailure.readFailed }
        guard info.st_mode & S_IFMT == S_IFREG else { throw ImportFailure.unsafePath }
        let limit = 256 * 1024
        guard info.st_size <= limit else { throw ImportFailure.fileTooLarge }
        var data = Data()
        while data.count <= limit,
              let chunk = try file.read(upToCount: limit + 1 - data.count), !chunk.isEmpty {
            data.append(chunk)
        }
        guard data.count <= limit else { throw ImportFailure.fileTooLarge }
        totalBytes += data.count
        guard totalBytes <= 4 * 1024 * 1024 else { throw ImportFailure.projectTooLarge }
        guard let contents = String(data: data, encoding: .utf8) else { throw ImportFailure.invalidUTF8 }
        documents[path] = contents
    }

    private static func relativePath(of url: URL, to root: URL) throws -> String {
        let rootPath = root.path
        let path = url.path
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        guard path.hasPrefix(prefix) else { throw ImportFailure.unsafePath }
        return String(path.dropFirst(prefix.count))
    }

    private static func validatePath(_ path: String) throws {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !components.isEmpty, !path.contains("\\"),
              !path.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              !components.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) else {
            throw ImportFailure.unsafePath
        }
        guard !components.contains(where: { $0.hasPrefix(".") }) else {
            throw ImportFailure.hiddenFile
        }
    }
}

private enum ImportFailure: Error {
    case duplicatePath, fileTooLarge, hiddenFile, invalidUTF8, markdownOnly, noMarkdown, projectTooLarge, readFailed, symlink, unsafePath

    var englishDescription: String {
        switch self {
        case .duplicatePath: return "Two files have the same relative path."
        case .fileTooLarge: return "A Markdown file is larger than 256 KiB."
        case .hiddenFile: return "Hidden files and .git are not allowed."
        case .invalidUTF8: return "A Markdown file is not valid UTF-8."
        case .markdownOnly: return "Only .md Markdown files can be imported."
        case .noMarkdown: return "No Markdown files were found."
        case .projectTooLarge: return "The selected project is larger than 4 MiB."
        case .readFailed: return "The selected file or folder could not be read."
        case .symlink: return "Symbolic links are not allowed."
        case .unsafePath: return "An unsafe or traversing path was rejected."
        }
    }

    var indonesianDescription: String {
        switch self {
        case .duplicatePath: return "Dua file memiliki jalur relatif yang sama."
        case .fileTooLarge: return "File Markdown lebih besar dari 256 KiB."
        case .hiddenFile: return "File tersembunyi dan .git tidak diizinkan."
        case .invalidUTF8: return "File Markdown bukan UTF-8 yang valid."
        case .markdownOnly: return "Hanya file Markdown .md yang dapat diimpor."
        case .noMarkdown: return "Tidak ada file Markdown yang ditemukan."
        case .projectTooLarge: return "Proyek yang dipilih lebih besar dari 4 MiB."
        case .readFailed: return "File atau folder yang dipilih tidak dapat dibaca."
        case .symlink: return "Symbolic link tidak diizinkan."
        case .unsafePath: return "Jalur tidak aman atau traversal ditolak."
        }
    }
}
