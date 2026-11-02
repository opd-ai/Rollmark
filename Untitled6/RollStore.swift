import SwiftUI

@MainActor
final class RollStore: ObservableObject {
    @Published private(set) var rolls: [Roll] = []

    private static let fileURL: URL = {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return directory.appendingPathComponent("rollmark.json")
    }()

    init() {
        load()
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: Self.fileURL),
              let decoded = try? JSONDecoder().decode([Roll].self, from: data) else { return }
        rolls = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(rolls) else { return }
        try? data.write(to: Self.fileURL, options: .atomic)
    }

    // MARK: Rolls

    func nextRollNumber() -> Int {
        (rolls.map(\.number).max() ?? 0) + 1
    }

    func add(_ roll: Roll) {
        rolls.insert(roll, at: 0)
        save()
    }

    func update(_ roll: Roll) {
        mutate(roll.id) { current in
            current = roll
        }
    }

    func delete(_ roll: Roll) {
        rolls.removeAll { $0.id == roll.id }
        save()
    }

    // MARK: Frames

    func nextFrameNumber(for rollID: UUID) -> Int {
        guard let roll = rolls.first(where: { $0.id == rollID }) else { return 1 }
        return (roll.frames.map(\.number).max() ?? 0) + 1
    }

    func addFrame(_ frame: Frame, to rollID: UUID) {
        mutate(rollID) { roll in
            roll.frames.append(frame)
        }
    }

    func updateFrame(_ frame: Frame, in rollID: UUID) {
        mutate(rollID) { roll in
            if let index = roll.frames.firstIndex(where: { $0.id == frame.id }) {
                roll.frames[index] = frame
            }
        }
    }

    func deleteFrame(_ frameID: UUID, in rollID: UUID) {
        mutate(rollID) { roll in
            roll.frames.removeAll { $0.id == frameID }
        }
    }

    // MARK: Helpers

    private func mutate(_ rollID: UUID, _ change: (inout Roll) -> Void) {
        guard let index = rolls.firstIndex(where: { $0.id == rollID }) else { return }
        change(&rolls[index])
        save()
    }
}