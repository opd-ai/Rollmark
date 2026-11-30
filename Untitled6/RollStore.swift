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

    /// Adds a batch of imported rolls at the front of the library in the order they arrived,
    /// leaving every roll already there untouched.
    func add(contentsOf newRolls: [Roll]) {
        guard !newRolls.isEmpty else { return }
        rolls.insert(contentsOf: newRolls, at: 0)
        save()
    }

    func update(_ roll: Roll) {
        mutate(roll.id) { current in
            current = roll
        }
    }

    /// Adds a copy of `roll` to the library: the same title, camera, lens, film stock, ISO and
    /// capacity, numbered next in the library, starting Fresh with an empty log and no reminder.
    func duplicate(_ roll: Roll) -> Roll {
        let copy = Roll(
            number: nextRollNumber(),
            title: roll.title,
            camera: roll.camera,
            lens: roll.lens,
            filmStock: roll.filmStock,
            iso: roll.iso,
            status: .fresh,
            capacity: roll.capacity
        )
        add(copy)
        return copy
    }

    func delete(_ roll: Roll) {
        FramePhotoStore.delete(names: roll.frames.flatMap(\.photoIDs))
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

    /// Stars or un-stars a frame. The star lives on the frame itself, so deleting the frame clears it.
    func togglePick(forFrame frameID: UUID, in rollID: UUID) {
        mutate(rollID) { roll in
            if let index = roll.frames.firstIndex(where: { $0.id == frameID }) {
                roll.frames[index].isPick.toggle()
            }
        }
    }

    func deleteFrame(_ frameID: UUID, in rollID: UUID) {
        let photos = rolls.first { $0.id == rollID }?
            .frames.first { $0.id == frameID }?
            .photoIDs ?? []
        FramePhotoStore.delete(names: photos)

        mutate(rollID) { roll in
            roll.frames.removeAll { $0.id == frameID }
        }
    }

    /// Removes a batch of frames and every photo hanging on them in one go, leaving the frames the
    /// selection did not hold exactly as they were.
    func deleteFrames(_ frameIDs: Set<UUID>, in rollID: UUID) {
        guard !frameIDs.isEmpty else { return }

        let photos = rolls.first { $0.id == rollID }?
            .frames.filter { frameIDs.contains($0.id) }
            .flatMap(\.photoIDs) ?? []
        FramePhotoStore.delete(names: photos)

        mutate(rollID) { roll in
            roll.frames.removeAll { frameIDs.contains($0.id) }
        }
    }

    /// Stars or un-stars a whole batch of frames at once, as the selection asked for.
    func setPick(_ isPick: Bool, forFrames frameIDs: Set<UUID>, in rollID: UUID) {
        guard !frameIDs.isEmpty else { return }

        mutate(rollID) { roll in
            for index in roll.frames.indices where frameIDs.contains(roll.frames[index].id) {
                roll.frames[index].isPick = isPick
            }
        }
    }

    // MARK: Exposure quick-picks

    /// The exposures the roll used most recently, newest frame first and each pair once.
    /// Only frames carrying both an aperture and a shutter speed count, so the quick-pick
    /// row fills in both fields rather than half an exposure.
    func recentExposures(for rollID: UUID, limit: Int = 3) -> [ExposurePair] {
        guard let roll = rolls.first(where: { $0.id == rollID }) else { return [] }

        var seen: Set<String> = []
        var pairs: [ExposurePair] = []

        for frame in roll.frames.sorted(by: { $0.number > $1.number }) {
            let aperture = frame.aperture.trimmingCharacters(in: .whitespacesAndNewlines)
            let shutterSpeed = frame.shutterSpeed.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !aperture.isEmpty, !shutterSpeed.isEmpty else { continue }

            let pair = ExposurePair(aperture: aperture, shutterSpeed: shutterSpeed)
            guard seen.insert(pair.identifier).inserted else { continue }

            pairs.append(pair)
            if pairs.count >= limit { break }
        }

        return pairs
    }

    // MARK: Helpers

    private func mutate(_ rollID: UUID, _ change: (inout Roll) -> Void) {
        guard let index = rolls.firstIndex(where: { $0.id == rollID }) else { return }
        change(&rolls[index])
        save()
    }
}