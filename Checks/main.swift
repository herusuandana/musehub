import Foundation

let suite = "MuseHub.ProfileCheck.\(UUID().uuidString)"
guard let defaults = UserDefaults(suiteName: suite) else { fatalError("No test domain") }
defer { defaults.removePersistentDomain(forName: suite) }
let reopened = try Profiles.load(from: defaults)
precondition(reopened.saved.isEmpty && reopened.archived.isEmpty)
let legacy = (1...10).map { index in
    let slot = AccountSlot(id: UUID(), name: "Akun \(index)")
    return ["id": slot.id.uuidString, "name": slot.name, "avatar": slot.avatar, "visits": 7] as [String: Any]
}
defaults.set(try JSONSerialization.data(withJSONObject: legacy), forKey: "profiles")
let migrated = try Profiles.load(from: defaults)
precondition(migrated.saved.isEmpty && migrated.archived.count == 10 && migrated.archived.allSatisfy { $0.visits == 7 })
var confirmed = migrated
confirmed.confirm(confirmed.archived[1])
try confirmed.save(to: defaults)
let saved = try Profiles.load(from: defaults)
precondition(saved.saved.count == 1 && saved.archived.count == 9)
precondition(saved.saved[0].id == migrated.archived[1].id)
precondition(UsageReading.parse(["500M tokens per week", "18M tokens left"]) == "18M tokens left")
precondition(UsageReading.parse(["Sisa token: 12.000"]) == "Sisa token: 12.000")
precondition(UsageReading.parse(["82% used", "0 tokens remaining"]) == "0 tokens remaining")
precondition(UsageReading.parse(["70% remaining", "80% remaining"]) == nil)
precondition(UsageReading.parse(["500M tokens per week", "90% used"]) == nil)
let invalid = try JSONEncoder().encode(Profiles(saved: [saved.saved[0], saved.saved[0]], archived: []))
defaults.set(invalid, forKey: "profiles.v2")
do {
    _ = try Profiles.load(from: defaults)
    fatalError("Duplicate sessions accepted")
} catch CocoaError.fileReadCorruptFile {
    precondition(defaults.data(forKey: "profiles.v2") == invalid)
}

let team = Array(migrated.archived.prefix(3))
for rounds in 1...3 {
    var session = Discussion(members: team, rounds: rounds)
    for turn in 0...team.count * rounds {
        let author = team[turn % team.count]
        precondition(session.next?.id == author.id)
        precondition(session.accept("reply-\(turn)", from: author.id))
    }
    precondition(session.next == nil && session.replies.count == session.limit)
}
var stopped = Discussion(members: team, rounds: 2)
stopped.stop()
precondition(stopped.next == nil && !stopped.accept("late", from: team[0].id))
var duplicate = Discussion(members: team, rounds: 1)
precondition(duplicate.accept("Report", from: team[0].id))
precondition(!duplicate.accept(" report ", from: team[1].id) && duplicate.next == nil)
var wrong = Discussion(members: team, rounds: 1)
precondition(!wrong.accept("wrong", from: team[1].id) && wrong.next == nil)
precondition(Discussion(members: team, rounds: 4).next == nil)
precondition(Discussion(members: [team[0]], rounds: 1).next == nil)
