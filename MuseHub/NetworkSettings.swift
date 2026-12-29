import Foundation
import Network
import Security
import SwiftUI
import WebKit

/// Network controls for Muse.ai WebKit profiles. Changes take effect after the
/// affected session is closed and reopened.
@MainActor struct NetworkSettings: View {
    private let slots: [AccountSlot]

    @AppStorage("english") private var english = false
    @State private var selectedID: UUID?
    @State private var loaded = false
    @State private var inheritsGlobal = true
    @State private var proxy = ProxyRecord()
    @State private var apiKeys: [APIKey] = []
    @State private var keyDraft = APIKey()
    @State private var editingKey = false
    @State private var revealKey = false
    @State private var errorMessage: String?

    init(slots: [AccountSlot]) { self.slots = slots }

    var body: some View {
        Form {
            Section {
                Picker(english ? "Profile" : "Profil", selection: $selectedID) {
                    Text(english ? "Global proxy default" : "Proxy bawaan global").tag(nil as UUID?)
                    ForEach(slots) { slot in Text(slot.name).tag(Optional(slot.id)) }
                }
            }
            if loaded {
                Section {
                    if selectedID != nil {
                        Toggle(english ? "Use global default" : "Gunakan bawaan global", isOn: $inheritsGlobal)
                    }
                    if selectedID == nil || !inheritsGlobal { proxyFields }
                    Button(english ? "Save proxy" : "Simpan proxy", action: saveProxy)
                } header: {
                    Text("HTTP CONNECT")
                } footer: {
                    Text(english
                         ? "Close and reopen the affected sessions after saving. This proxy is for Muse.ai and manual IP checks only. It is not a VPN."
                         : "Tutup dan buka kembali sesi terkait setelah menyimpan. Proxy ini hanya untuk Muse.ai dan cek IP manual, bukan VPN.")
                }
                if let id = selectedID {
                    Section(english ? "Personal API keys" : "Kunci API pribadi") {
                        ForEach(apiKeys) { key in
                            Button(key.name) { edit(key) }
                                .swipeActions {
                                    Button(english ? "Delete" : "Hapus", role: .destructive) {
                                        saveKeys(apiKeys.filter { $0.id != key.id }, for: id)
                                    }
                                }
                        }
                        Button(english ? "Add key" : "Tambah kunci") { edit(APIKey()) }
                    }
                }
            } else {
                Button(english ? "Reload settings" : "Muat ulang pengaturan", action: load)
            }
        }
        .navigationTitle(english ? "Network" : "Jaringan")
        .onChange(of: selectedID, initial: true) { load() }
        .sheet(isPresented: $editingKey, onDismiss: { keyDraft = APIKey(); revealKey = false }) {
            keyEditor
                .modifier(errorAlert)
        }
        .modifier(errorAlert)
    }

    private var errorAlert: NetworkErrorAlert { NetworkErrorAlert(english: english, message: $errorMessage) }

    @ViewBuilder private var proxyFields: some View {
        Toggle(english ? "Enable proxy" : "Aktifkan proxy", isOn: $proxy.enabled)
        if proxy.enabled {
            TextField(english ? "Proxy host" : "Host proxy", text: $proxy.host)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            TextField("Port", text: $proxy.port).keyboardType(.numberPad)
            TextField(english ? "Username (optional)" : "Nama pengguna (opsional)", text: $proxy.username)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            SecureField(english ? "Password (optional)" : "Kata sandi (opsional)", text: $proxy.password)
            Toggle(english ? "Use TLS to proxy" : "Gunakan TLS ke proxy", isOn: $proxy.tls)
            if !proxy.tls && !proxy.username.isEmpty {
                Text(english ? "Proxy credentials are not encrypted without TLS to the proxy."
                     : "Kredensial proxy tidak terenkripsi tanpa TLS ke proxy.")
                    .font(.caption)
            }
        }
    }

    private var keyEditor: some View {
        NavigationStack {
            Form {
                TextField(english ? "Name" : "Nama", text: $keyDraft.name)
                if revealKey {
                    TextField("API key", text: $keyDraft.value)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                } else {
                    SecureField("API key", text: $keyDraft.value)
                }
                Toggle(english ? "Show key" : "Tampilkan kunci", isOn: $revealKey)
            }
            .navigationTitle(english ? "API key" : "Kunci API")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(english ? "Cancel" : "Batal") { editingKey = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(english ? "Save" : "Simpan") {
                        guard let id = selectedID else { return }
                        keyDraft.name = keyDraft.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        var keys = apiKeys
                        if let index = keys.firstIndex(where: { $0.id == keyDraft.id }) { keys[index] = keyDraft }
                        else { keys.append(keyDraft) }
                        if saveKeys(keys, for: id) { editingKey = false }
                    }
                    .disabled(keyDraft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                              || keyDraft.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func load() {
        loaded = false
        do {
            let record = try Keychain.load(ProxyRecord.self, account: Self.proxyAccount(selectedID))
            inheritsGlobal = selectedID != nil && record == nil
            proxy = record ?? ProxyRecord()
            if let id = selectedID {
                apiKeys = try Keychain.load([APIKey].self, account: Self.keyAccount(id)) ?? []
            } else {
                apiKeys = []
            }
            loaded = true
        } catch { errorMessage = error.localizedDescription }
    }

    private func saveProxy() {
        let account = Self.proxyAccount(selectedID)
        do {
            if selectedID != nil && inheritsGlobal {
                try Keychain.delete(account: account)
                proxy = ProxyRecord()
            } else {
                _ = try proxy.configuration()
                try Keychain.save(proxy, account: account)
            }
        } catch SettingsError.invalidProxy {
            errorMessage = english ? "Enter a valid host and port (1–65535). A password requires a username."
                : "Masukkan host dan port yang valid (1–65535). Kata sandi memerlukan nama pengguna."
        } catch { errorMessage = error.localizedDescription }
    }

    private func edit(_ key: APIKey) {
        keyDraft = key
        editingKey = true
    }

    @discardableResult private func saveKeys(_ keys: [APIKey], for id: UUID) -> Bool {
        do {
            if keys.isEmpty { try Keychain.delete(account: Self.keyAccount(id)) }
            else { try Keychain.save(keys, account: Self.keyAccount(id)) }
            apiKeys = keys
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private static func proxyAccount(_ id: UUID?) -> String { "proxy.\(id?.uuidString ?? "global")" }
    private static func keyAccount(_ id: UUID) -> String { "keys.\(id.uuidString)" }

    /// Call for a Muse account's identified data store before constructing its
    /// WKWebView. Propagate failures instead of opening an unproxied session.
    /// Close and reopen affected sessions to pick up saved changes.
    @MainActor static func apply(to store: WKWebsiteDataStore, id: UUID) throws {
        guard store.identifier == id else { throw SettingsError.wrongStore }
        let record = try Keychain.load(ProxyRecord.self, account: proxyAccount(id))
            ?? Keychain.load(ProxyRecord.self, account: proxyAccount(nil))
        guard let record else {
            store.proxyConfigurations = []
            return
        }
        if let proxy = try record.configuration() { store.proxyConfigurations = [proxy] }
        else { store.proxyConfigurations = [] }
    }
}

private struct NetworkErrorAlert: ViewModifier {
    let english: Bool
    @Binding var message: String?

    func body(content: Content) -> some View {
        content.alert(english ? "Network settings" : "Pengaturan jaringan", isPresented: Binding(
            get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: { Text(message ?? "") }
    }
}

private struct ProxyRecord: Codable {
    var enabled = false
    var host = ""
    var port = "8080"
    var username = ""
    var password = ""
    var tls = true

    func configuration() throws -> Network.ProxyConfiguration? {
        guard enabled else { return nil }
        let host = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let username = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let dnsName = !host.isEmpty && host.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 46
        }
        guard (dnsName || IPv6Address(host) != nil), let rawPort = UInt16(port), rawPort > 0,
              let endpointPort = NWEndpoint.Port(rawValue: rawPort), !username.isEmpty || password.isEmpty else {
            throw SettingsError.invalidProxy
        }
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: endpointPort)
        var proxy = Network.ProxyConfiguration(httpCONNECTProxy: endpoint, tlsOptions: tls ? NWProtocolTLS.Options() : nil)
        if !username.isEmpty { proxy.applyCredential(username: username, password: password) }
        proxy.matchDomains = ["muse.ai", "www.muse.ai", "api64.ipify.org"]
        proxy.allowFailover = false
        return proxy
    }
}

private struct APIKey: Codable, Identifiable {
    var id = UUID()
    var name = ""
    var value = ""
}

private enum Keychain {
    private static let service = "com.heru.musehub.network"

    static func load<T: Decodable>(_ type: T.Type, account: String) throws -> T? {
        var query = item(account)
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw SettingsError.keychain(status) }
        guard let data = result as? Data else { throw CocoaError(.fileReadCorruptFile) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    static func save<T: Encodable>(_ value: T, account: String) throws {
        let query = item(account)
        let attributes = [kSecValueData as String: try JSONEncoder().encode(value)]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = attributes[kSecValueData as String]
            add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            let addStatus = SecItemAdd(add as CFDictionary, nil)
            if addStatus != errSecSuccess { throw SettingsError.keychain(addStatus) }
        } else if status != errSecSuccess { throw SettingsError.keychain(status) }
    }

    static func delete(account: String) throws {
        let status = SecItemDelete(item(account) as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound { throw SettingsError.keychain(status) }
    }

    private static func item(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }
}

private enum SettingsError: LocalizedError {
    case wrongStore, invalidProxy, keychain(OSStatus)

    var errorDescription: String? {
        switch self {
        case .wrongStore: return "The WebKit store does not match the Muse profile."
        case .invalidProxy: return "Invalid HTTP CONNECT proxy settings."
        case .keychain(let status): return "Keychain error (\(status))."
        }
    }
}
