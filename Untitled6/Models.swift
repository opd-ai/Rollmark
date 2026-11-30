import SwiftUI

// MARK: - Palette

enum Palette {
    static let background = Color(red: 0.12, green: 0.10, blue: 0.08)
    static let paper = Color(red: 0.96, green: 0.93, blue: 0.88)
    static let paperMuted = Color(red: 0.90, green: 0.86, blue: 0.79)
    static let ink = Color(red: 0.17, green: 0.14, blue: 0.11)
    static let inkSecondary = Color(red: 0.45, green: 0.40, blue: 0.34)
    static let amber = Color(red: 0.83, green: 0.54, blue: 0.11)
    static let shadow = Color(red: 0.05, green: 0.04, blue: 0.02)
}

// MARK: - Development status

enum DevelopmentStatus: String, Codable, CaseIterable, Identifiable {
    case fresh = "Fresh"
    case shot = "Shot"
    case developing = "In the tank"
    case scanned = "Scanned"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .fresh: return Color(red: 0.47, green: 0.44, blue: 0.40)
        case .shot: return Palette.amber
        case .developing: return Color(red: 0.30, green: 0.46, blue: 0.58)
        case .scanned: return Color(red: 0.38, green: 0.54, blue: 0.28)
        }
    }
}

// MARK: - Models

struct Frame: Identifiable, Encodable, Hashable {
    var id: UUID = UUID()
    var number: Int
    var title: String
    var note: String = ""
    var shutterSpeed: String = ""
    var aperture: String = ""
    var metering: String = ""
    var createdAt: Date = Date()
    /// File names of the frame's photos, kept in the app's own storage, in the order they were added.
    var photoIDs: [String] = []
    /// Whether the frame is one of the roll's picks, starred by the user.
    var isPick: Bool = false
}

extension Frame: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, number, title, note, shutterSpeed, aperture, metering, createdAt, photoIDs, isPick
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        number = try container.decode(Int.self, forKey: .number)
        title = try container.decode(String.self, forKey: .title)
        note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        shutterSpeed = try container.decodeIfPresent(String.self, forKey: .shutterSpeed) ?? ""
        aperture = try container.decodeIfPresent(String.self, forKey: .aperture) ?? ""
        metering = try container.decodeIfPresent(String.self, forKey: .metering) ?? ""
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        photoIDs = try container.decodeIfPresent([String].self, forKey: .photoIDs) ?? []
        isPick = try container.decodeIfPresent(Bool.self, forKey: .isPick) ?? false
    }
}

extension Frame {
    /// "f/8 @ 1/250 · +1 for highlights" — nil when no exposure details were logged.
    var exposureLine: String? {
        var parts: [String] = []
        if !aperture.isEmpty && !shutterSpeed.isEmpty {
            parts.append("\(aperture) @ \(shutterSpeed)")
        } else {
            if !aperture.isEmpty { parts.append(aperture) }
            if !shutterSpeed.isEmpty { parts.append(shutterSpeed) }
        }
        if !metering.isEmpty { parts.append(metering) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Case-insensitive match against the frame's title, its note and its exposure line.
    func matches(_ query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return true }

        if title.lowercased().contains(needle) { return true }
        if note.lowercased().contains(needle) { return true }
        if let exposureLine, exposureLine.lowercased().contains(needle) { return true }

        return false
    }
}

struct Roll: Identifiable, Encodable, Hashable {
    /// The standard 36-exposure roll, used when a roll carries no capacity of its own.
    static let defaultCapacity: Int = 36

    var id: UUID = UUID()
    var number: Int = 1
    var title: String
    var camera: String = ""
    var lens: String = ""
    var filmStock: String = ""
    var iso: String = ""
    var status: DevelopmentStatus = .fresh
    var createdAt: Date = Date()
    var frames: [Frame] = []
    /// How many exposures the roll holds: 36, 24, 12, or any number typed freely.
    var capacity: Int = Roll.defaultCapacity
    /// The roll's own development time in seconds, stored by the darkroom timer; 0 when none is saved.
    var developSeconds: Int = 0
    /// When the user asked to be reminded to develop this roll; nil when no reminder is pending.
    var reminderDate: Date?

    /// Lower sorts earlier: rolls still moving through the pipeline first.
    var progressOrder: Int {
        switch status {
        case .shot: return 0
        case .developing: return 1
        case .fresh: return 2
        case .scanned: return 3
        }
    }

    var isInProgress: Bool {
        status == .shot || status == .developing
    }

    /// Case-insensitive match against the roll's title, camera, film stock and frame notes.
    func matches(_ query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return true }

        if title.lowercased().contains(needle) { return true }
        if camera.lowercased().contains(needle) { return true }
        if filmStock.lowercased().contains(needle) { return true }

        return frames.contains { frame in
            frame.title.lowercased().contains(needle) || frame.note.lowercased().contains(needle)
        }
    }
}

extension Roll: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, number, title, camera, lens, filmStock, iso, status, createdAt, frames, capacity, developSeconds, reminderDate
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        number = try container.decodeIfPresent(Int.self, forKey: .number) ?? 1
        title = try container.decode(String.self, forKey: .title)
        camera = try container.decodeIfPresent(String.self, forKey: .camera) ?? ""
        lens = try container.decodeIfPresent(String.self, forKey: .lens) ?? ""
        filmStock = try container.decodeIfPresent(String.self, forKey: .filmStock) ?? ""
        iso = try container.decodeIfPresent(String.self, forKey: .iso) ?? ""
        status = try container.decodeIfPresent(DevelopmentStatus.self, forKey: .status) ?? .fresh
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        frames = try container.decodeIfPresent([Frame].self, forKey: .frames) ?? []
        // Rolls saved before capacity existed are standard 36-exposure rolls.
        let storedCapacity = try container.decodeIfPresent(Int.self, forKey: .capacity) ?? Roll.defaultCapacity
        capacity = storedCapacity > 0 ? storedCapacity : Roll.defaultCapacity
        developSeconds = max(try container.decodeIfPresent(Int.self, forKey: .developSeconds) ?? 0, 0)
        reminderDate = try container.decodeIfPresent(Date.self, forKey: .reminderDate)
    }
}

// MARK: - Confirmations

/// The roll a duplicate just added, enough to say where the copy is in the library.
struct RollConfirmation: Identifiable, Equatable {
    let id = UUID()
    let number: Int

    /// `Roll 7 added` — the short word that the copy is there.
    var text: String {
        "Roll \(number) added"
    }
}

// MARK: - Progress through a roll

extension Roll {
    /// "24 / 36 exposed" — how far through the roll the log is.
    var exposedLine: String {
        "\(frames.count) / \(capacity) exposed"
    }

    /// 0…1, capped so a roll shot past its capacity still fills the bar.
    var exposureProgress: Double {
        guard capacity > 0 else { return 0 }
        return min(Double(frames.count) / Double(capacity), 1)
    }

    /// Whether every exposure the roll holds has been logged.
    var isComplete: Bool {
        capacity > 0 && frames.count >= capacity
    }
}

// MARK: - Exposure quick-picks

/// One exposure a quick-pick chip fills in: an aperture and a shutter speed together.
struct ExposurePair: Identifiable, Hashable {
    var aperture: String
    var shutterSpeed: String

    /// "f/8 @ 1/250" — what the chip reads.
    var label: String {
        "\(aperture) @ \(shutterSpeed)"
    }

    /// "f/8 at 1/250" — how the chip is spoken.
    var spokenLabel: String {
        "\(aperture) at \(shutterSpeed)"
    }

    /// Case-insensitive, so the same exposure never fills the row twice.
    var identifier: String {
        label.lowercased()
    }

    var id: String { identifier }

    /// The pairs the quick-pick row offers before the roll's own recent exposures.
    static let common: [ExposurePair] = [
        ExposurePair(aperture: "f/8", shutterSpeed: "1/250"),
        ExposurePair(aperture: "f/5.6", shutterSpeed: "1/125"),
        ExposurePair(aperture: "f/11", shutterSpeed: "1/500")
    ]

    /// Whether the editor's fields already hold exactly this pair.
    func isApplied(aperture apertureField: String, shutterSpeed shutterField: String) -> Bool {
        aperture.caseInsensitiveCompare(apertureField.trimmingCharacters(in: .whitespaces)) == .orderedSame
            && shutterSpeed.caseInsensitiveCompare(shutterField.trimmingCharacters(in: .whitespaces)) == .orderedSame
    }
}

// MARK: - Picks

extension Roll {
    /// How many of the roll's frames the user starred.
    var pickCount: Int {
        frames.reduce(0) { $1.isPick ? $0 + 1 : $0 }
    }

    /// "3 picks" — nil when no frame is starred, so the header card stays quiet.
    var picksLine: String? {
        let count = pickCount
        guard count > 0 else { return nil }
        return count == 1 ? "1 pick" : "\(count) picks"
    }
}

// MARK: - Roll progress views

/// Where a roll stands: the "exposed" line, a done chip at capacity, and a thin amber bar.
struct RollProgress: View {
    let roll: Roll

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(roll.exposedLine)
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundStyle(Palette.inkSecondary)
                    .contentTransition(.numericText())

                Spacer(minLength: 0)

                if roll.isComplete {
                    RollCompleteChip()
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }

            RollProgressBar(progress: roll.exposureProgress)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(roll.isComplete ? "\(roll.exposedLine), roll complete" : roll.exposedLine)
    }
}

/// A slim amber bar, filled to `progress` between 0 and 1.
struct RollProgressBar: View {
    let progress: Double

    private var clamped: Double {
        min(max(progress, 0), 1)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Palette.ink.opacity(0.12))

                Capsule()
                    .fill(Palette.amber)
                    .frame(width: clamped <= 0 ? 0 : max(proxy.size.width * clamped, 4))
            }
        }
        .frame(height: 4)
        .animation(.snappy(duration: 0.3), value: clamped)
        .accessibilityHidden(true)
    }
}

/// Shown once the frames logged reach the roll's capacity.
struct RollCompleteChip: View {
    var body: some View {
        Text("Roll complete")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(Palette.amber.opacity(0.18)))
            .overlay(Capsule().strokeBorder(Palette.amber.opacity(0.55), lineWidth: 1))
            .foregroundStyle(Palette.amber)
    }
}

// MARK: - Gear presets

/// A saved kit: a named camera and lens, with a film stock and ISO to fill in too.
struct GearPreset: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var camera: String = ""
    var lens: String = ""
    var filmStock: String = ""
    var iso: String = ""

    /// "Nikon FM2 · 50mm f/1.8"
    var equipmentLine: String {
        [camera, lens].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// "Portra 400 · ISO 400"
    var filmLine: String {
        var parts: [String] = []
        if !filmStock.isEmpty { parts.append(filmStock) }
        if !iso.isEmpty { parts.append("ISO \(iso)") }
        return parts.joined(separator: " · ")
    }

    /// Whether a roll already carries exactly what this preset fills in.
    func isApplied(toCamera camera: String, lens: String) -> Bool {
        let typedCamera = camera.trimmingCharacters(in: .whitespacesAndNewlines)
        let typedLens = lens.trimmingCharacters(in: .whitespacesAndNewlines)

        return self.camera.caseInsensitiveCompare(typedCamera) == .orderedSame
            && self.lens.caseInsensitiveCompare(typedLens) == .orderedSame
    }
}

// MARK: - Status chip

struct StatusChip: View {
    let status: DevelopmentStatus

    var body: some View {
        Text(status.rawValue)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(status.color.opacity(0.18)))
            .overlay(Capsule().strokeBorder(status.color.opacity(0.45), lineWidth: 1))
            .foregroundStyle(status.color)
    }
}

// MARK: - Film frame badge

struct FrameBadge: View {
    let number: Int

    var body: some View {
        VStack(spacing: 3) {
            sprockets
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Palette.ink)
                Text(String(format: "%02d", number))
                    .font(.system(.footnote, design: .monospaced).weight(.bold))
                    .foregroundStyle(Palette.paper)
            }
            .frame(width: 46, height: 34)
            sprockets
        }
    }

    private var sprockets: some View {
        HStack(spacing: 5) {
            ForEach(0..<4, id: \.self) { _ in
                Circle()
                    .frame(width: 3.5, height: 3.5)
                    .foregroundStyle(Palette.ink.opacity(0.3))
            }
        }
    }
}