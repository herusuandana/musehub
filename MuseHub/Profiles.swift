import Foundation

struct AccountSlot: Identifiable, Codable {
    let id: UUID
    var name: String
    var avatar = "person.crop.circle.fill"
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
            result = Profiles(archived: old)
        } else { return Profiles() }
        let all = result.saved + result.archived
        guard Set(all.map(\.id)).count == all.count else { throw CocoaError(.fileReadCorruptFile) }
        return result
    }

    mutating func confirm(_ profile: AccountSlot) {
        guard !saved.contains(where: { $0.id == profile.id }) else { return }
        archived.removeAll { $0.id == profile.id }
        saved.append(profile)
    }

    func save(to defaults: UserDefaults) throws {
        defaults.set(try JSONEncoder().encode(self), forKey: "profiles.v2")
    }
}
