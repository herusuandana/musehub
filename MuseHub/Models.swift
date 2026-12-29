import WebKit
import Combine

@MainActor
final class AccountStore: ObservableObject {
    @Published private(set) var profiles = Profiles()
    var slots: [AccountSlot] { profiles.saved }
    @Published var issue: String?
    @Published var selected: UUID?
    @Published var loading = Set<UUID>()
    @Published private(set) var browsers: [UUID: WKWebView] = [:]
    private var observations: [UUID: AnyCancellable] = [:]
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
        config.allowsInlineMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = false
        config.mediaTypesRequiringUserActionForPlayback = .all
        let page = WKWebView(frame: .zero, configuration: config)
        page.allowsBackForwardNavigationGestures = true
        guard let home = URL(string: "https://muse.ai/") else { throw URLError(.badURL) }
        page.load(URLRequest(url: home))
        return page
    }

    func open(_ id: UUID, existing: WKWebView? = nil) -> Bool {
        guard slots.contains(where: { $0.id == id }) else { return false }
        if browsers[id] == nil {
            do {
                let page = try existing ?? makePage(id)
                observations[id] = page.publisher(for: \.isLoading).sink { [weak self] busy in
                    if busy { self?.loading.insert(id) } else { self?.loading.remove(id) }
                }
                browsers[id] = page
            } catch { issue = error.localizedDescription; return false }
        }
        if let selected, selected != id { browsers[selected]?.pauseAllMediaPlayback(completionHandler: nil) }
        selected = id
        return true
    }

    func archive(_ id: UUID) {
        guard let index = slots.firstIndex(where: { $0.id == id }) else { return }
        if update({ profiles in
            let slot = profiles.saved.remove(at: index)
            profiles.archived.append(slot)
        }) { close(id) }
    }

    func close(_ index: UUID) {
        observations[index] = nil
        loading.remove(index)
        browsers[index]?.pauseAllMediaPlayback(completionHandler: nil)
        browsers.removeValue(forKey: index)?.stopLoading()
        if selected == index { selected = nil }
    }
}
