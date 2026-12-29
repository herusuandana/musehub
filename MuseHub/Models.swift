import Foundation

struct AccountSlot: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var avatar: String
    var isActive: Bool
    var lastActivity: Date?
    init(id: UUID = UUID(), name: String, avatar: String = "person.crop.circle", isActive: Bool = false, lastActivity: Date? = nil) {
        self.id = id; self.name = name; self.avatar = avatar; self.isActive = isActive; self.lastActivity = lastActivity
    }
}

@MainActor
final class AccountStore: ObservableObject {
    @Published var slots = (1...10).map { AccountSlot(name: "Akun \($0)") }
    @Published var selectedSlotID: UUID?
    @Published var broadcastText = ""
    @Published var language = "Indonesia"
    var selectedSlot: AccountSlot? { slots.first { $0.id == selectedSlotID } }
    func activate(_ slot: AccountSlot) {
        guard let i = slots.firstIndex(where: { $0.id == slot.id }) else { return }
        slots[i].isActive = true; slots[i].lastActivity = Date(); selectedSlotID = slot.id
    }
}
