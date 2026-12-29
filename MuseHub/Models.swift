import WebKit
import Combine

@MainActor
final class AccountStore: ObservableObject {
    @Published var slots: [AccountSlot] {
        didSet {
            do { try AccountSlot.save(slots, to: .standard) }
            catch { issue = error.localizedDescription }
        }
    }
    @Published var issue: String?
    @Published var selected: Int?
    @Published var results: [Int: String] = [:]
    @Published var sending = false
    @Published var loading = Set<Int>()
    @Published var processing: Int?
    private var observations: [Int: AnyCancellable] = [:]
    private var english: Bool { UserDefaults.standard.bool(forKey: "english") }
    private(set) var browsers: [Int: WKWebView] = [:]

    init() {
        do { slots = try AccountSlot.load(from: .standard) }
        catch {
            slots = []
            issue = (english ? "Cannot read profiles: " : "Profil tidak dapat dibaca: ") + error.localizedDescription
        }
    }

    func open(_ index: Int, retainOthers: Bool) -> Bool {
        if browsers[index] == nil {
            let config = WKWebViewConfiguration()
            config.websiteDataStore = WKWebsiteDataStore(forIdentifier: slots[index].id)
            do { try NetworkSettings.apply(to: config.websiteDataStore, id: slots[index].id) }
            catch {
                issue = error.localizedDescription
                return false
            }
            let page = WKWebView(frame: .zero, configuration: config)
            page.allowsBackForwardNavigationGestures = true
            guard let home = URL(string: "https://muse.ai/") else { return false }
            observations[index] = page.publisher(for: \.isLoading).sink { [weak self] busy in
                if busy { self?.loading.insert(index) } else { self?.loading.remove(index) }
            }
            page.load(URLRequest(url: home))
            browsers[index] = page
        }
        slots[index].visits += 1
        slots[index].lastVisit = Date()
        selected = index
        if !retainOthers { closeOthers() }
        return true
    }

    func closeOthers() {
        for index in Array(browsers.keys) where index != selected { close(index) }
    }

    func close(_ index: Int) {
        observations[index] = nil
        loading.remove(index)
        browsers.removeValue(forKey: index)?.stopLoading()
        results[index] = nil
        if selected == index { selected = nil }
    }

    func broadcast(_ message: String) async {
        guard !sending else { return }
        sending = true
        defer { sending = false; processing = nil }
        results.removeAll()
        for (index, page) in browsers.sorted(by: { $0.key < $1.key }) {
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
