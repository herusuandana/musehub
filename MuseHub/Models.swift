import WebKit
import Combine

@MainActor
final class AccountStore: ObservableObject {
    @Published private(set) var profiles = Profiles()
    var slots: [AccountSlot] { profiles.saved }
    @Published var issue: String?
    @Published var selected: UUID?
    @Published var results: [UUID: String] = [:]
    @Published var sending = false
    @Published var loading = Set<UUID>()
    @Published var processing: UUID?
    @Published private(set) var browsers: [UUID: WKWebView] = [:]
    private var observations: [UUID: AnyCancellable] = [:]
    private var english: Bool { UserDefaults.standard.bool(forKey: "english") }
    private(set) var unavailable = false

    init() {
        do { profiles = try Profiles.load(from: .standard) }
        catch { unavailable = true; issue = error.localizedDescription }
    }

    @discardableResult func update(_ change: (inout Profiles) -> Void) -> Bool {
        guard !unavailable else { return false }
        var next = profiles
        change(&next)
        do { try next.save(to: .standard); profiles = next; return true }
        catch { issue = error.localizedDescription; return false }
    }

    func makePage(_ id: UUID) throws -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier: id)
        try NetworkSettings.apply(to: config.websiteDataStore, id: id)
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = false
        config.mediaTypesRequiringUserActionForPlayback = .all
        let page = WKWebView(frame: .zero, configuration: config)
        page.allowsBackForwardNavigationGestures = true
        guard let home = URL(string: "https://muse.ai/") else { throw URLError(.badURL) }
        page.load(URLRequest(url: home))
        return page
    }

    func open(_ id: UUID, retainOthers: Bool, existing: WKWebView? = nil) -> Bool {
        guard let index = slots.firstIndex(where: { $0.id == id }) else { return false }
        if browsers[id] == nil {
            do {
                let page = try existing ?? makePage(id)
                observations[id] = page.publisher(for: \.isLoading).sink { [weak self] busy in
                    if busy { self?.loading.insert(id) } else { self?.loading.remove(id) }
                }
                browsers[id] = page
            } catch { issue = error.localizedDescription; return false }
        }
        update { $0.saved[index].visits += 1; $0.saved[index].lastVisit = Date() }
        selected = id
        if !retainOthers { closeOthers() }
        return true
    }

    func archive(_ id: UUID) {
        guard let index = slots.firstIndex(where: { $0.id == id }) else { return }
        if update({ profiles in
            let slot = profiles.saved.remove(at: index)
            profiles.archived.append(slot)
        }) { close(id) }
    }

    struct Identity { let name: String; let photo: Data? }

    static func identity(_ page: WKWebView, completion: @escaping (Identity?) -> Void) {
        let script = #"""
        if (!['https://muse.ai','https://www.muse.ai'].includes(location.origin)) return null;
        const visible = e => e.getClientRects().length && getComputedStyle(e).visibility === 'visible';
        const nodes = [...document.querySelectorAll('[data-testid="agent-name"],[data-testid="muse-name"],input[aria-label="Agent name" i],input[aria-label="Muse name" i],input[aria-label="Nama agen" i]')].filter(visible);
        if (nodes.length !== 1) return null;
        const name = (nodes[0].value || nodes[0].innerText || '').trim();
        if (!name || name.length > 80 || name.includes('\n')) return null;
        const pics = [...document.querySelectorAll('img[data-testid="agent-avatar"],img[alt="Muse avatar" i],img[alt="Agent avatar" i],img[alt="Avatar agen" i]')].filter(visible);
        if (pics.length !== 1 || !pics[0].naturalWidth) return {name};
        const canvas = document.createElement('canvas'); canvas.width = canvas.height = 128;
        canvas.getContext('2d').drawImage(pics[0],0,0,128,128);
        try { return {name, photo:canvas.toDataURL('image/jpeg',0.85).split(',')[1]}; }
        catch (err) { if (err.name === 'SecurityError') return {name}; throw err; }
        """#
        page.callAsyncJavaScript(script, arguments: [:], in: nil, in: .defaultClient) { result in
            guard case let .success(raw) = result, let values = raw as? [String: String],
                  let name = values["name"] else { completion(nil); return }
            completion(Identity(name: name, photo: values["photo"].flatMap { Data(base64Encoded: $0) }))
        }
    }

    func sync(_ id: UUID, page: WKWebView) {
        Self.identity(page) { [weak self, weak page] identity in
            guard let self, let page, self.browsers[id] === page,
                  let i = self.slots.firstIndex(where: { $0.id == id }) else { return }
            guard let identity else {
                self.issue = self.english ? "Open your agent profile and retry." : "Buka profil agen di Muse lalu coba lagi."
                return
            }
            guard self.update({ profiles in
                profiles.saved[i].name = identity.name
                if let photo = identity.photo { profiles.saved[i].agentPhoto = photo }
            }) else { return }
            self.issue = identity.name + (identity.photo != nil ? "" : (self.english ? " (avatar unavailable)" : " (avatar tidak terbaca)"))
        }
    }

    func readUsage(for id: UUID) {
        guard let page = browsers[id], !page.isLoading else {
            issue = english ? "Wait for Muse to finish loading." : "Tunggu hingga Muse selesai dimuat."
            return
        }
        page.callAsyncJavaScript(Self.usageScript, arguments: [:], in: nil, in: .defaultClient) { [weak self, weak page] result in
            guard let self, let page, self.browsers[id] === page,
                  let index = self.slots.firstIndex(where: { $0.id == id }) else { return }
            do {
                let raw = try result.get()
                guard let lines = raw as? [String], let label = UsageReading.parse(lines) else {
                    self.issue = self.english ? "Open Settings > General > Usage in Muse. No clear remaining balance found." : "Buka Settings > General > Usage di Muse. Sisa kuota belum terbaca dengan jelas."
                    return
                }
                if self.update({ $0.saved[index].usage = UsageReading(label: label, date: Date()) }) { self.issue = label }
            } catch { self.issue = error.localizedDescription }
        }
    }

    static let usageScript = #"""
    if (!['https://muse.ai','https://www.muse.ai'].includes(location.origin)) return [];
    const visible = e => e.getClientRects().length && getComputedStyle(e).visibility === 'visible';
    const area = [...document.querySelectorAll('dialog,[role=dialog],main,[role=main]')].find(e =>
      visible(e) && [...e.querySelectorAll('h1,h2,h3,h4,[role=heading],label,span')].some(h =>
        visible(h) && /^(weekly usage|usage|pemakaian|penggunaan|penggunaan mingguan)$/i.test(h.innerText.trim())));
    if (!area) return [];
    return area.innerText.split(/\n/).map(s=>s.trim()).filter(s=>s.length<=70 && /\d/.test(s) && /token|%/i.test(s));
    """#

    func closeOthers() {
        for index in Array(browsers.keys) where index != selected { close(index) }
    }

    func close(_ index: UUID) {
        observations[index] = nil
        loading.remove(index)
        browsers.removeValue(forKey: index)?.stopLoading()
        results[index] = nil
        if selected == index { selected = nil }
    }

    func broadcast(_ message: String, to recipients: Set<UUID>) async {
        guard !sending else { return }
        sending = true
        defer { sending = false; processing = nil }
        results.removeAll()
        for index in slots.map(\.id) where recipients.contains(index) {
            guard let page = browsers[index] else { continue }
            processing = index
            guard !page.isLoading else { results[index] = english ? "Loading" : "Masih memuat"; continue }
            let status: String = await withCheckedContinuation { continuation in
                page.callAsyncJavaScript(Self.submit, arguments: ["message": message, "en": english], in: nil, in: .defaultClient) { result in
                    switch result {
                    case .success(let value): continuation.resume(returning: value as? String ?? (self.english ? "Unconfirmed" : "Tidak ada konfirmasi"))
                    case .failure(let error): continuation.resume(returning: error.localizedDescription)
                    }
                }
            }
            results[index] = status
        }
    }

    // ponytail: Hanya formulir chat yang dikenali. Gunakan API resmi bila tersedia.
    static let submit = #"""
    if (!['https://muse.ai','https://www.muse.ai'].includes(location.origin)) return en ? 'Not a Muse page' : 'Bukan halaman Muse';
    const fields = [...document.querySelectorAll('form textarea')].filter(t =>
        t.getClientRects().length && !t.disabled && !t.readOnly &&
        /message|pesan|prompt|chat|ask/i.test([t.name,t.placeholder,t.getAttribute('aria-label')].join(' ')));
    if (fields.length !== 1) return en ? 'Open one Muse chat' : 'Buka satu formulir chat Muse';
    const field = fields[0];
    if (field.value) return en ? 'Existing draft' : 'Draf sudah ada';
    const buttons = [...field.form.querySelectorAll('button')].filter(b => b.getClientRects().length &&
        /^(send|kirim)( message| pesan)?$/i.test((b.getAttribute('aria-label') || b.innerText).trim()));
    if (buttons.length !== 1) return en ? 'Send button not found' : 'Tombol kirim tidak dikenali';
    Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype,'value').set.call(field,message);
    field.dispatchEvent(new Event('input',{bubbles:true}));
    const button = buttons[0];
    if (button.disabled || !button.isConnected || button.getAttribute('aria-disabled') === 'true' || field.value !== message) return en ? 'Check draft' : 'Periksa draf';
    button.click();
    return en ? 'Send tapped, check chat' : 'Kirim ditekan, periksa chat';
    """#
}
