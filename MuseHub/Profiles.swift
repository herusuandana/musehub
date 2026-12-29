import Foundation

struct AccountSlot: Identifiable, Codable {
    let id: UUID
    var name: String
    var avatar = "person.crop.circle.fill"
    var visits = 0
    var lastVisit: Date?

    static func load(from defaults: UserDefaults) throws -> [AccountSlot] {
        if let data = defaults.data(forKey: "profiles") {
            let saved = try JSONDecoder().decode([AccountSlot].self, from: data)
            guard saved.count == 10, Set(saved.map(\.id)).count == 10 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return saved
        }
        let slots = (1...10).map { AccountSlot(id: UUID(), name: "Akun \($0)") }
        try save(slots, to: defaults)
        return slots
    }

    static func save(_ slots: [AccountSlot], to defaults: UserDefaults) throws {
        defaults.set(try JSONEncoder().encode(slots), forKey: "profiles")
    }
}
