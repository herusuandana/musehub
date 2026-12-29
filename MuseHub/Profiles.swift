import Foundation

struct AccountSlot: Identifiable, Codable {
    let id: UUID
    var name: String
    var avatar = "person.crop.circle.fill"
    var visits = 0
    var lastVisit: Date?
    var usage: UsageReading?
    var agentPhoto: Data?
}

struct Profiles: Codable {
    var saved: [AccountSlot] = []
    var archived: [AccountSlot] = []

    static func load(from defaults: UserDefaults) throws -> Profiles {
        let decoder = JSONDecoder()
        let result: Profiles
        if let data = defaults.data(forKey: "profiles.v2") {
            result = try decoder.decode(Self.self, from: data)
        } else if let data = defaults.data(forKey: "profiles") {
            let old = try decoder.decode([AccountSlot].self, from: data)
            guard old.count == 10 else { throw CocoaError(.fileReadCorruptFile) }
            result = Profiles(archived: old)
        } else { return Profiles() }
        let all = result.saved + result.archived
        guard result.saved.count <= 10, Set(all.map(\.id)).count == all.count else { throw CocoaError(.fileReadCorruptFile) }
        return result
    }

    mutating func confirm(_ profile: AccountSlot) {
        guard saved.count < 10, !saved.contains(where: { $0.id == profile.id }) else { return }
        archived.removeAll { $0.id == profile.id }
        saved.append(profile)
    }

    func save(to defaults: UserDefaults) throws {
        defaults.set(try JSONEncoder().encode(self), forKey: "profiles.v2")
    }
}

struct UsageReading: Codable {
    let label: String
    let date: Date

    static func parse(_ lines: [String]) -> String? {
        let amount = #"(?:\d[\d.,]*\s*(?:[KMB]|juta|ribu|miliar)?\s*(?:tokens?|%))"#
        let balance = #"(?:remaining|left|available|tersisa|sisa|tersedia)"#
        let pattern = "^(?:\(amount)\\s*\(balance)|\(balance)\\s*:?\\s*\(amount)|(?:tokens?\\s*\(balance)|\(balance)\\s*tokens?)\\s*:?\\s*\\d[\\d.,]*\\s*[KMB%]?)$"
        let matches = Set(lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter {
            $0.count <= 70 && $0.range(of: pattern, options: [.caseInsensitive, .regularExpression]) != nil
        })
        return matches.count == 1 ? matches.first : nil
    }
}
