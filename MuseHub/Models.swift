import WebKit
import Combine

struct AccountSlot: Identifiable, Codable {
    let id: UUID
    var name: String
    var avatar = "person.crop.circle.fill"
    var visits = 0
    var lastVisit: Date?
}

@MainActor
final class AccountStore: ObservableObject {
    @Published var slots: [AccountSlot] {
        didSet {
            do { UserDefaults.standard.set(try JSONEncoder().encode(slots), forKey: "profiles") }
            catch { issue = error.localizedDescription }
        }
    }
    @Published var issue: String?
    @Published var selected: Int?
    @Published var results: [Int: String] = [:]
    @Published var sending = false
    private(set) var browsers: [Int: WKWebView] = [:]

    init() {
        if let data = UserDefaults.standard.data(forKey: "profiles") {
            do {
                let saved = try JSONDecoder().decode([AccountSlot].self, from: data)
                guard saved.count == 10, Set(saved.map(\.id)).count == 10 else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                slots = saved
            } catch {
                slots = []
                issue = "Profil tidak dapat dibaca: " + error.localizedDescription
            }
        } else {
            slots = (1...10).map { AccountSlot(id: UUID(), name: "Akun \($0)") }
        }
    }

    func open(_ index: Int) {
        if browsers[index] == nil {
            let config = WKWebViewConfiguration()
            config.websiteDataStore = WKWebsiteDataStore(forIdentifier: slots[index].id)
            let page = WKWebView(frame: .zero, configuration: config)
            page.allowsBackForwardNavigationGestures = true
            guard let home = URL(string: "https://muse.ai/") else { return }
            page.load(URLRequest(url: home))
            browsers[index] = page
        }
        slots[index].visits += 1
        slots[index].lastVisit = Date()
        selected = index
    }

    func close(_ index: Int) {
        browsers.removeValue(forKey: index)?.stopLoading()
        results[index] = nil
        if selected == index { selected = nil }
    }

    func broadcast(_ message: String) async {
        guard !sending else { return }
        sending = true
        defer { sending = false }
        results.removeAll()
        for (index, page) in browsers.sorted(by: { $0.key < $1.key }) {
            guard !page.isLoading else { results[index] = "Masih memuat"; continue }
            let status: String = await withCheckedContinuation { continuation in
                page.callAsyncJavaScript(Self.submit, arguments: ["message": message], in: nil, in: .page) { result in
                    switch result {
                    case .success(let value): continuation.resume(returning: value as? String ?? "Tidak ada konfirmasi")
                    case .failure(let error): continuation.resume(returning: error.localizedDescription)
                    }
                }
            }
            results[index] = status
        }
    }

    // ponytail: Hanya formulir chat yang dikenali. Gunakan API resmi bila tersedia.
    static let submit = #"""
    if (!['https://muse.ai','https://www.muse.ai'].includes(location.origin)) return 'Bukan halaman Muse';
    const fields = [...document.querySelectorAll('form textarea')].filter(t =>
        t.getClientRects().length && !t.disabled && !t.readOnly &&
        /message|pesan|prompt|chat|ask/i.test([t.name,t.placeholder,t.getAttribute('aria-label')].join(' ')));
    if (fields.length !== 1) return 'Buka satu formulir chat Muse';
    const field = fields[0];
    if (field.value) return 'Draf sudah ada';
    const buttons = [...field.form.querySelectorAll('button')].filter(b => b.getClientRects().length &&
        /^(send|kirim)( message| pesan)?$/i.test((b.getAttribute('aria-label') || b.innerText).trim()));
    if (buttons.length !== 1) return 'Tombol kirim tidak dikenali';
    Object.getOwnPropertyDescriptor(HTMLTextAreaElement.prototype,'value').set.call(field,message);
    field.dispatchEvent(new Event('input',{bubbles:true}));
    const button = buttons[0];
    if (button.disabled || !button.isConnected || button.getAttribute('aria-disabled') === 'true' || field.value !== message) return 'Periksa draf';
    button.click();
    return 'Kirim ditekan, periksa chat';
    """#
}
