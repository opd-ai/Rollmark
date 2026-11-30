import SwiftUI

/// The defaults a new roll opens with, plus the two capture feedback switches.
/// Everything is kept on this device in a small file of its own.
@MainActor
final class SettingsStore: ObservableObject {
    /// The capacities offered as one-tap chips; any other number comes from the custom field.
    static let capacityChoices = [36, 24, 12]

    /// The range a capacity typed freely is kept inside.
    static let capacityRange = 1...999

    /// How many exposures a new roll starts with.
    @Published var defaultCapacity: Int = Roll.defaultCapacity {
        didSet { save() }
    }

    /// The status a new roll starts with: fresh film, or one already shot.
    @Published var defaultStatus: DevelopmentStatus = .fresh {
        didSet { save() }
    }

    /// The gear preset that fills in camera, lens, film stock and ISO for a new roll; nil for none.
    @Published var defaultPresetID: UUID? {
        didSet { save() }
    }

    /// Whether the capture bar gives a short haptic tap as a frame is logged.
    @Published var shutterHapticsEnabled: Bool = true {
        didSet { save() }
    }

    /// Whether a small pill names the frame after it is saved from the capture bar.
    @Published var savedConfirmationEnabled: Bool = true {
        didSet { save() }
    }

    /// Guards the file writes while the saved values are being read in.
    private var isLoading = true

    private static let fileURL: URL = {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return directory.appendingPathComponent("rollmark-settings.json")
    }()

    init() {
        defer { isLoading = false }

        guard let stored = Self.read() else { return }

        defaultCapacity = Self.clampCapacity(stored.defaultCapacity)
        // A new roll only ever starts fresh or shot.
        defaultStatus = stored.defaultStatus == .shot ? .shot : .fresh
        defaultPresetID = stored.defaultPresetID
        shutterHapticsEnabled = stored.shutterHapticsEnabled
        savedConfirmationEnabled = stored.savedConfirmationEnabled
    }

    // MARK: Persistence

    private static func read() -> StoredSettings? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(StoredSettings.self, from: data)
    }

    private func save() {
        guard !isLoading else { return }

        let stored = StoredSettings(
            defaultCapacity: defaultCapacity,
            defaultStatus: defaultStatus,
            defaultPresetID: defaultPresetID,
            shutterHapticsEnabled: shutterHapticsEnabled,
            savedConfirmationEnabled: savedConfirmationEnabled
        )

        guard let data = try? JSONEncoder().encode(stored) else { return }
        try? data.write(to: Self.fileURL, options: .atomic)
    }

    // MARK: Helpers

    /// The saved preset that fills in a new roll, when it still exists in the gear list.
    func defaultPreset(in presets: [GearPreset]) -> GearPreset? {
        guard let id = defaultPresetID else { return nil }
        return presets.first { $0.id == id }
    }

    /// Keeps a freely typed capacity inside the range the field accepts.
    static func clampCapacity(_ value: Int) -> Int {
        min(max(value, capacityRange.lowerBound), capacityRange.upperBound)
    }
}

// MARK: - Stored form

private struct StoredSettings: Encodable {
    var defaultCapacity: Int
    var defaultStatus: DevelopmentStatus
    var defaultPresetID: UUID?
    var shutterHapticsEnabled: Bool
    var savedConfirmationEnabled: Bool
}

extension StoredSettings: Decodable {
    private enum CodingKeys: String, CodingKey {
        case defaultCapacity, defaultStatus, defaultPresetID, shutterHapticsEnabled, savedConfirmationEnabled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        defaultCapacity = try container.decodeIfPresent(Int.self, forKey: .defaultCapacity) ?? Roll.defaultCapacity
        defaultStatus = try container.decodeIfPresent(DevelopmentStatus.self, forKey: .defaultStatus) ?? .fresh
        defaultPresetID = try container.decodeIfPresent(UUID.self, forKey: .defaultPresetID)
        shutterHapticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .shutterHapticsEnabled) ?? true
        savedConfirmationEnabled = try container.decodeIfPresent(Bool.self, forKey: .savedConfirmationEnabled) ?? true
    }
}
