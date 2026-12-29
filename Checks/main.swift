import Foundation

let suite = "MuseHub.ProfileCheck.\(UUID().uuidString)"
guard let defaults = UserDefaults(suiteName: suite) else { fatalError("No test domain") }
defer { defaults.removePersistentDomain(forName: suite) }
let reopened = try Profiles.load(from: defaults)
precondition(reopened.saved.isEmpty && reopened.archived.isEmpty)
let legacy = (1...12).map { index in
    let slot = AccountSlot(id: UUID(), name: "Akun \(index)")
    return ["id": slot.id.uuidString, "name": slot.name, "avatar": slot.avatar, "visits": 7] as [String: Any]
}
defaults.set(try JSONSerialization.data(withJSONObject: legacy), forKey: "profiles")
let migrated = try Profiles.load(from: defaults)
precondition(migrated.saved.isEmpty && migrated.archived.map(\.id.uuidString) == legacy.compactMap { $0["id"] as? String })
var confirmed = migrated
confirmed.confirm(confirmed.archived[1])
try confirmed.save(to: defaults)
let saved = try Profiles.load(from: defaults)
precondition(saved.saved.count == 1 && saved.archived.count == legacy.count - 1)
precondition(saved.saved[0].id == migrated.archived[1].id)
confirmed.confirm(saved.saved[0])
confirmed.confirm(confirmed.archived[0])
try confirmed.save(to: defaults)
let pair = try Profiles.load(from: defaults)
precondition(pair.saved.map(\.id) == [migrated.archived[1].id, migrated.archived[0].id])
precondition(pair.archived.count == legacy.count - 2)
for profile in pair.archived { confirmed.confirm(profile) }
let extra = AccountSlot(id: UUID(), name: "Extra")
confirmed.confirm(extra)
try confirmed.save(to: defaults)
let restored = try Profiles.load(from: defaults)
precondition(restored.archived.isEmpty && restored.saved.count == legacy.count + 1)
precondition(restored.saved.last?.id == extra.id)
let invalid = try JSONEncoder().encode(Profiles(saved: [saved.saved[0], saved.saved[0]], archived: []))
defaults.set(invalid, forKey: "profiles.v2")
do {
    _ = try Profiles.load(from: defaults)
    fatalError("Duplicate sessions accepted")
} catch CocoaError.fileReadCorruptFile {
    precondition(defaults.data(forKey: "profiles.v2") == invalid)
}
