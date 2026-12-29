import SwiftUI
import WebKit

@MainActor
final class TeamSession: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var history = UserDefaults.standard.stringArray(forKey: "team.history") ?? []
    @Published private(set) var turn = 0
    private var discussion: Discussion?
    private var generation = UUID()
    private var timeout: Timer?
    private weak var activePage: WKWebView?
    private var english: Bool { UserDefaults.standard.bool(forKey: "english") }

    private func record(_ text: String) {
        history.append(text)
        history = Array(history.suffix(100))
        UserDefaults.standard.set(history, forKey: "team.history")
    }

    func clear() {
        guard !running else { return }
        history = []
        UserDefaults.standard.removeObject(forKey: "team.history")
    }

    func start(_ members: [AccountSlot], topic: String, rounds: Int, store: AccountStore) {
        guard !running, !store.sending, !topic.isEmpty,
              members.allSatisfy({ store.browsers[$0.id]?.isLoading == false }) else { return }
        let plan = Discussion(members: members, rounds: rounds)
        guard plan.next != nil else { return }
        discussion = plan
        running = true
        turn = 0
        record("\(Date().formatted()) · \(topic)")
        advance(topic, store: store)
    }

    func stop(_ reason: String? = nil) {
        guard running else { return }
        generation = UUID()
        discussion?.stop()
        timeout?.invalidate()
        timeout = nil
        activePage?.callAsyncJavaScript("globalThis.finishTeamTurn?.()", arguments: [:], in: nil, in: .defaultClient, completionHandler: nil)
        activePage = nil
        running = false
        record(reason ?? (english ? "Stopped" : "Dihentikan"))
    }

    private func advance(_ topic: String, store: AccountStore) {
        guard let plan = discussion, let agent = plan.next else {
            stop(english ? "Discussion complete" : "Diskusi selesai")
            return
        }
        guard let page = store.browsers[agent.id], !page.isLoading,
              UIApplication.shared.applicationState == .active else {
            stop(english ? "Session unavailable" : "Sesi tidak siap")
            return
        }
        let token = UUID()
        generation = token
        activePage = page
        let marker = "END_" + token.uuidString
        let message = plan.prompt(topic: topic, end: marker)
        turn = plan.replies.count + 1
        record("\(turn)/\(plan.limit) · \(agent.name)")
        timeout = Timer.scheduledTimer(withTimeInterval: 120, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == token else { return }
                self.stop(self.english ? "Timed out. Check the chat." : "Waktu habis. Periksa chat.")
            }
        }
        let args: [String: Any] = ["message": message, "marker": marker, "en": english]
        page.callAsyncJavaScript(Self.exchange, arguments: args, in: nil, in: .defaultClient) { [weak self, weak page] result in
            guard let self, self.running, self.generation == token else { return }
            self.timeout?.invalidate()
            do {
                let raw = try result.get()
                if let error = raw as? String { self.stop(error); return }
                guard let page, store.browsers[agent.id] === page,
                      let data = raw as? [String: String], let reply = data["reply"],
                      self.discussion?.accept(reply, from: agent.id) == true else {
                    self.stop(self.english ? "Duplicate or invalid reply" : "Jawaban berulang atau tidak valid")
                    return
                }
                self.record("\(agent.name): \(reply)")
                self.advance(topic, store: store)
            } catch { self.stop(error.localizedDescription) }
        }
    }

    private static let exchange = #"""
    const submit = () => {
    \#(AccountStore.submit)
    };
    if (!['https://muse.ai','https://www.muse.ai'].includes(location.origin)) return 'Muse.ai only';
    const result = submit();
    if (result !== true) return result;
    return await new Promise(resolve => {
        const finish = value => {
            observer.disconnect();
            delete globalThis.finishTeamTurn;
            resolve(value || null);
        };
        const inspect = () => {
            const nodes = document.querySelectorAll('[data-message-author-role="assistant"],[data-role="assistant"],[data-testid="assistant-message"]');
            for (const node of nodes) {
                if (!node.getClientRects().length || node.getAttribute('aria-busy') === 'true') continue;
                const text = node.innerText.trim();
                if (!text.endsWith('\n' + marker) || text.includes(message)) continue;
                finish({reply:text.slice(0,-marker.length).trim()});
                return;
            }
        };
        const observer = new MutationObserver(inspect);
        globalThis.finishTeamTurn = finish;
        observer.observe(document.body, {childList:true,subtree:true,characterData:true,attributes:true,attributeFilter:['aria-busy']});
        inspect();
    });
    """#
}

struct TeamView: View {
    @EnvironmentObject private var store: AccountStore
    @Environment(\.scenePhase) private var phase
    @AppStorage("english") private var english = false
    @AppStorage("team.lead") private var lead = ""
    @AppStorage("team.rounds") private var rounds = 1
    @AppStorage("team.topic") private var topic = "Dunia Piko: koordinasikan progres, pembagian tugas dan rencana produksi berikutnya."
    @StateObject private var team = TeamSession()
    @State private var confirm = false

    private var members: [AccountSlot] {
        let active = store.slots.filter { !($0.teamRole ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard let first = active.first(where: { $0.id.uuidString == lead }) else { return [] }
        return [first] + active.filter { $0.id != first.id }
    }

    private var confirmation: String {
        let names = members.map(\.name).joined(separator: ", ")
        let limit = members.count * rounds + 1
        return english ? "\(names) · Up to \(limit) messages" : "\(names) · Maksimal \(limit) pesan"
    }

    private var ready: Bool {
        members.count >= 2 && !topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            members.allSatisfy { store.browsers[$0.id]?.isLoading == false }
    }

    var body: some View {
        Form {
            if team.running {
                ProgressView(value: Double(team.turn), total: Double(max(1, members.count * rounds + 1)))
                Button(english ? "Stop" : "Hentikan", role: .destructive) { team.stop() }
            } else {
                Section(english ? "Team" : "Tim") {
                    Text(english ? "Open a chat for each account. Assign a role to join; leave blank to exclude." : "Buka chat setiap akun. Isi peran untuk ikut, kosongkan untuk mengecualikan.")
                    ForEach(store.slots) { slot in
                        VStack(alignment: .leading) {
                            Text(slot.name).font(.headline)
                            TextField(english ? "Role" : "Peran", text: Binding(get: { slot.teamRole ?? "" }, set: { value in
                                guard let i = store.slots.firstIndex(where: { $0.id == slot.id }) else { return }
                                store.update { $0.saved[i].teamRole = String(value.prefix(100)) }
                            }))
                            if store.browsers[slot.id] == nil { Text(english ? "Chat closed" : "Chat belum dibuka").font(.caption) }
                        }
                    }
                    Picker(english ? "Coordinator" : "Koordinator", selection: $lead) {
                        Text(english ? "Choose" : "Pilih").tag("")
                        ForEach(store.slots) { Text($0.name).tag($0.id.uuidString) }
                    }
                }
                Section(english ? "Discussion" : "Diskusi") {
                    TextField(english ? "Goal" : "Tujuan", text: $topic, axis: .vertical)
                    Stepper("\(rounds) " + (english ? "rounds" : "putaran"), value: $rounds, in: 1...3)
                    Text(english ? "Include the coordinator and at least one other role. Keep this screen open. Each turn can spend tokens." : "Isi peran koordinator dan minimal satu anggota. Biarkan layar ini terbuka. Setiap giliran dapat memakai token.").font(.footnote)
                    Button(english ? "Start discussion" : "Mulai diskusi") { confirm = true }
                        .disabled(!ready)
                        .confirmationDialog(english ? "Share replies automatically?" : "Bagikan jawaban otomatis?", isPresented: $confirm, titleVisibility: .visible) {
                            Button(english ? "Start" : "Mulai") { team.start(members, topic: topic, rounds: rounds, store: store) }
                        } message: {
                            Text(confirmation)
                        }
                }
            }
            Section(english ? "Local history" : "Riwayat lokal") {
                ForEach(team.history.indices.reversed(), id: \.self) { i in Text(team.history[i]).textSelection(.enabled) }
                if !team.running && !team.history.isEmpty { Button(english ? "Clear history" : "Hapus riwayat", role: .destructive) { team.clear() } }
            }
        }
        .navigationTitle(english ? "Autonomous team" : "Tim otonom")
        .onDisappear { team.stop() }
        .onChange(of: phase) { _, state in if state != .active { team.stop() } }
    }
}
