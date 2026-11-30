import SwiftUI

@MainActor
final class GearStore: ObservableObject {
    @Published private(set) var presets: [GearPreset] = []

    private static let fileURL: URL = {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return directory.appendingPathComponent("rollmark-gear.json")
    }()

    init() {
        load()
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: Self.fileURL),
              let decoded = try? JSONDecoder().decode([GearPreset].self, from: data) else { return }
        presets = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(presets) else { return }
        try? data.write(to: Self.fileURL, options: .atomic)
    }

    // MARK: Presets

    func add(_ preset: GearPreset) {
        presets.append(preset)
        save()
    }

    func update(_ preset: GearPreset) {
        guard let index = presets.firstIndex(where: { $0.id == preset.id }) else { return }
        presets[index] = preset
        save()
    }

    func delete(_ preset: GearPreset) {
        presets.removeAll { $0.id == preset.id }
        save()
    }
}
