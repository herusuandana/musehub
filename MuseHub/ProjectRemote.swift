import Foundation

struct RemoteDocument {
    let text: String
    let sha: String
}

struct ProjectRemote {
    let token: String

    private static let api = "https://api.github.com/repos/herusuandana/dunia-piko"
    private static let maxBytes = 256 * 1024
    private static let branch = "main"
    private static let unreserved = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
    private static let session = URLSession(configuration: .ephemeral, delegate: RedirectBlocker(), delegateQueue: nil)

    init(token: String) {
        self.token = token
    }

    static func allowed(_ path: String) -> Bool {
        guard !path.isEmpty, !path.contains("\\"), !path.contains("%"),
              path.rangeOfCharacter(from: .controlCharacters) == nil,
              path.split(separator: "/", omittingEmptySubsequences: false)
                  .allSatisfy({ !$0.isEmpty && !$0.hasPrefix(".") }) else { return false }
        let lower = path.lowercased()
        return lower.hasSuffix(".md") || lower.hasSuffix(".json")
    }

    func list() async throws -> [String] {
        let (data, _) = try await request(path: "/git/trees/\(Self.branch)?recursive=1")
        let tree = try JSONDecoder().decode(Tree.self, from: data)
        guard !tree.truncated else { throw Error.truncatedTree }
        return tree.tree.compactMap { entry in
            guard entry.type == "blob", entry.mode == "100644" || entry.mode == "100755",
                  Self.allowed(entry.path), let size = entry.size, (0...Self.maxBytes).contains(size) else { return nil }
            return entry.path
        }.sorted()
    }

    func fetch(_ path: String, ref: String = "main") async throws -> RemoteDocument {
        let endpoint = try contentsPath(path)
        guard !ref.isEmpty, ref.rangeOfCharacter(from: .controlCharacters) == nil else { throw Error.invalidResponse }
        let (data, _) = try await request(path: "\(endpoint)?ref=\(try encoded(ref))")
        let file = try JSONDecoder().decode(File.self, from: data)
        guard file.type == "file", file.path.utf8.elementsEqual(path.utf8), !file.sha.isEmpty,
              file.size >= 0 else { throw Error.invalidResponse }
        guard file.size <= Self.maxBytes else { throw Error.sizeLimit }
        guard file.encoding == "base64", let content = file.content,
              let bytes = Data(base64Encoded: content.filter { !$0.isWhitespace }),
              bytes.count == file.size, let text = String(data: bytes, encoding: .utf8) else {
            throw Error.invalidResponse
        }
        return RemoteDocument(text: text, sha: file.sha)
    }

    func history(_ path: String) async throws -> [String] {
        guard Self.allowed(path) else { throw Error.badPath }
        let endpoint = "/commits?sha=\(Self.branch)&path=\(try encoded(path))&per_page=100"
        var page = 1
        var result: [String] = []
        while true {
            let (data, response) = try await request(path: "\(endpoint)&page=\(page)")
            result += try JSONDecoder().decode([SHA].self, from: data).map(\.sha)
            guard response.value(forHTTPHeaderField: "Link")?.contains("rel=\"next\"") == true else { return result }
            page += 1
        }
    }

    func put(_ path: String, text: String, base: String?) async throws -> String {
        let endpoint = try contentsPath(path)
        guard text.utf8.count <= Self.maxBytes else { throw Error.sizeLimit }
        if let base, base.isEmpty { throw Error.conflict }
        if base == nil, try await exists(endpoint) { throw Error.conflict }

        let body = Write(message: "Update \(path)", content: Data(text.utf8).base64EncodedString(),
                         branch: Self.branch, sha: base)
        do {
            let (data, _) = try await request(path: endpoint, body: JSONEncoder().encode(body))
            return try JSONDecoder().decode(WriteResult.self, from: data).content.sha
        } catch Error.http(422) where base == nil {
            // A file created after the existence check makes GitHub require a SHA.
            if try await exists(endpoint) { throw Error.conflict }
            throw Error.http(422)
        }
    }

    enum Error: LocalizedError {
        case badPath, conflict, invalidResponse, notFound, sizeLimit, truncatedTree, http(Int)
        var errorDescription: String? {
            switch self {
            case .conflict: return "Konflik GitHub. Unduh dan bandingkan sebelum menerbitkan ulang."
            case .notFound: return "File tidak ditemukan atau akses repo ditolak."
            case .http(let code): return "GitHub HTTP \(code). Periksa izin token dan batas akses."
            case .badPath: return "Jalur tidak valid."
            case .invalidResponse: return "Respons GitHub tidak valid."
            case .sizeLimit: return "Ukuran file melebihi 256 KiB."
            case .truncatedTree: return "Daftar GitHub tidak lengkap. Indeks lama dipertahankan."
            }
        }
    }

    private func contentsPath(_ path: String) throws -> String {
        guard Self.allowed(path) else { throw Error.badPath }
        return "/contents/\(try encoded(path, preservingSlashes: true))"
    }

    private func encoded(_ value: String, preservingSlashes: Bool = false) throws -> String {
        var allowed = Self.unreserved
        if preservingSlashes { allowed.insert(charactersIn: "/") }
        guard let result = value.addingPercentEncoding(withAllowedCharacters: allowed) else { throw Error.invalidResponse }
        return result
    }

    private func exists(_ endpoint: String) async throws -> Bool {
        do {
            _ = try await request(path: "\(endpoint)?ref=\(Self.branch)")
            return true
        } catch Error.notFound {
            return false
        }
    }

    private func request(path: String, body: Data? = nil) async throws -> (Data, HTTPURLResponse) {
        guard let url = URL(string: Self.api + path) else { throw Error.invalidResponse }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        if let body {
            request.httpMethod = "PUT"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        let (data, response) = try await Self.session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw Error.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 404 { throw Error.notFound }
            if http.statusCode == 409 { throw Error.conflict }
            throw Error.http(http.statusCode)
        }
        return (data, http)
    }

    private struct Tree: Decodable {
        struct Entry: Decodable {
            let path: String
            let type: String
            let mode: String
            let size: Int?
        }
        let truncated: Bool
        let tree: [Entry]
    }

    private struct File: Decodable {
        let path: String
        let type: String
        let sha: String
        let size: Int
        let encoding: String?
        let content: String?
    }

    private struct SHA: Decodable { let sha: String }
    private struct WriteResult: Decodable { let content: SHA }

    private struct Write: Encodable {
        let message: String
        let content: String
        let branch: String
        let sha: String?
    }
}

private final class RedirectBlocker: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
