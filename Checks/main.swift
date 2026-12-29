import Foundation

let suite = "MuseHub.ProfileCheck.\(UUID().uuidString)"
guard let defaults = UserDefaults(suiteName: suite) else { fatalError("No test domain") }
defer { defaults.removePersistentDomain(forName: suite) }
let initial = try AccountSlot.load(from: defaults)
let reopened = try AccountSlot.load(from: defaults)
precondition(initial.count == 10 && initial.map(\.id) == reopened.map(\.id))
let legacy = initial.map { slot in
    ["id": slot.id.uuidString, "name": slot.name, "avatar": slot.avatar, "visits": 7] as [String: Any]
}
defaults.set(try JSONSerialization.data(withJSONObject: legacy), forKey: "profiles")
var migrated = try AccountSlot.load(from: defaults)
precondition(migrated.map(\.id) == initial.map(\.id) && migrated.allSatisfy { $0.visits == 7 })
migrated[1].name = "Work"
try AccountSlot.save(migrated, to: defaults)
let saved = try AccountSlot.load(from: defaults)
precondition(saved[1].name == "Work" && saved[0].name == initial[0].name)
let invalid = try JSONEncoder().encode(Array(repeating: initial[0], count: 10))
defaults.set(invalid, forKey: "profiles")
do {
    _ = try AccountSlot.load(from: defaults)
    fatalError("Duplicate sessions accepted")
} catch CocoaError.fileReadCorruptFile {
    precondition(defaults.data(forKey: "profiles") == invalid)
}
